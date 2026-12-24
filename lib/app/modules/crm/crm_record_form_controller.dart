import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/enums/save_result.dart';
import 'package:multimax/app/data/mixins/optimistic_locking_mixin.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/models/user_model.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_sheet.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';
import 'package:multimax/app/modules/global_widgets/user_picker_sheet.dart';

/// Reads, edits, stages and reassigns one lead or deal.
abstract class CrmRecordFormController<T> extends GetxController
    with OptimisticLockingMixin {
  final CrmProvider crm = Get.find<CrmProvider>();

  String get doctype;

  /// Lower case, for messages.
  String get noun;
  String get ownerField;

  /// The fields offered now; a new record may ask for others.
  List<CrmField> get fields;

  T parse(Map<String, dynamic> json);
  String titleOf(T record);
  String statusOf(T record);
  String ownerOf(T record);
  String modifiedOf(T record);

  /// What else stops a save, or null.
  String? problem() => null;

  /// Creates the record from the filled-in [values]; returns its name.
  Future<String> create(Map<String, dynamic> values);

  String name = '';
  final mode = 'view'.obs;
  final record = Rxn<T>();
  final stages = <CrmStatus>[].obs;
  final userNames = <String, String>{}.obs;
  final isLoading = true.obs;
  final isSaving = false.obs;
  final isChangingStage = false.obs;
  final isReassigning = false.obs;
  final isDirty = false.obs;
  final saveResult = SaveResult.idle.obs;
  final loadError = RxnString();

  final _values = <String, String>{}.obs;
  final _original = <String, String>{};
  final _inputs = <String, TextEditingController>{};
  Map<String, dynamic> _json = const {};

  /// First used by a tab of a saved record, when [name] is known.
  late final timeline = CrmTimelineController(doctype: doctype, name: name);

  bool get isNew => mode.value == 'new';
  bool get isEditable => mode.value != 'view';

  /// One change at a time, or the second would carry an outdated version.
  bool get isBusy =>
      isSaving.value || isChangingStage.value || isReassigning.value;

  String get me =>
      Get.find<AuthenticationController>().currentUser.value?.id ?? '';

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is Map) {
      name = '${args['name'] ?? ''}';
      mode.value = '${args['mode'] ?? 'view'}';
    }
    if (isNew) {
      isLoading.value = false;
    } else {
      load();
    }
    _loadStages();
    _loadUserNames();
  }

  @override
  void onClose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.onClose();
  }

  // Without these the form still works; the stage sheet asks again.
  Future<void> _loadStages() async {
    try {
      stages.assignAll(await crm.statuses(doctype));
    } catch (_) {}
  }

  Future<void> _loadUserNames() async {
    try {
      for (final user in await crm.crmUsers()) {
        userNames[user.id] = user.name;
      }
    } catch (_) {}
  }

  String ownerLabel(String user) => userNames[user] ?? user;

  CrmStatus? stageOf(String status) =>
      stages.firstWhereOrNull((stage) => stage.name == status);

  // ── Values ───────────────────────────────────────────────────────────────

  String value(String key) => _values[key] ?? '';

  TextEditingController inputFor(String key) =>
      _inputs.putIfAbsent(key, () => TextEditingController(text: value(key)));

  void setValue(String key, String text) {
    _values[key] = text;
    final input = _inputs[key];
    if (input != null && input.text != text) input.text = text;
    _updateDirty();
  }

  void _updateDirty() => isDirty.value = _changedKeys().isNotEmpty;

  Iterable<String> _changedKeys() =>
      _values.keys.where((key) => value(key).trim() != (_original[key] ?? ''));

  // ── Loading ──────────────────────────────────────────────────────────────

  Future<bool> load() async {
    isLoading.value = record.value == null;
    loadError.value = null;
    try {
      final response = await crm.get(doctype, name);
      if (isClosed) return false;
      final data = response.data is Map ? response.data['data'] : null;
      if (data is! Map) throw StateError('No document in the answer');
      apply(Map<String, dynamic>.from(data));
      return true;
    } catch (error) {
      if (isClosed) return false;
      final text = crmErrorText(error);
      if (record.value == null) {
        loadError.value = text;
      } else {
        AppNotification.error(text);
      }
      return false;
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  /// Shows the server's copy, keeping text that is typed and not yet saved.
  void apply(Map<String, dynamic> json) {
    final typed = {for (final key in _changedKeys().toList()) key: value(key)};
    _json = json;
    record.value = parse(json);
    for (final field in fields) {
      _original[field.key] = field.read(json);
    }
    for (final field in fields) {
      setValue(field.key, typed[field.key] ?? _original[field.key]!);
    }
    _updateDirty();
  }

  @override
  Future<void> reloadDocument() async {
    if (await load()) isStale.value = false;
    await timeline.refreshIfOpened();
  }

  // ── Editing ──────────────────────────────────────────────────────────────

  void edit() {
    if (mode.value == 'view' && record.value != null) mode.value = 'edit';
  }

  void confirmDiscard() => GlobalDialog.showUnsavedChanges(
    onDiscard: () {
      isDirty.value = false;
      Get.back();
    },
  );

  Future<void> save() async {
    if (isBusy) return;
    final wrong =
        fields
            .map((field) => field.error(value(field.key).trim()))
            .nonNulls
            .firstOrNull ??
        problem();
    if (wrong != null) {
      saveResult.value = SaveResult.error;
      AppNotification.error(wrong);
      return;
    }
    if (checkStaleAndBlock()) return;
    final changes = {
      for (final field in fields)
        if (value(field.key).trim() != (_original[field.key] ?? ''))
          field.key: field.write(value(field.key).trim()),
    };
    if (!isNew && changes.isEmpty) {
      mode.value = 'view';
      return;
    }
    isSaving.value = true;
    try {
      if (isNew) {
        name = await create(changes);
        // From here the record exists: another Save must not make a second.
        mode.value = 'view';
        _settle();
        await load();
      } else {
        await _update(changes, saved: true);
        mode.value = 'view';
      }
      saveResult.value = SaveResult.success;
      AppNotification.success('Saved');
    } catch (error) {
      if (handleVersionConflict(error)) return;
      saveResult.value = SaveResult.error;
      AppNotification.error(crmErrorText(error));
    } finally {
      isSaving.value = false;
    }
  }

  /// Marks what is typed as saved.
  void _settle() {
    for (final key in _values.keys) {
      _original[key] = value(key).trim();
    }
    _updateDirty();
  }

  /// Sends [changes] with the version that was read. [saved] says that they
  /// are the typed text, which then no longer counts as unsaved.
  Future<void> _update(
    Map<String, dynamic> changes, {
    bool saved = false,
  }) async {
    final response = await crm.update(doctype, name, {
      ...changes,
      'modified': modifiedOf(record.value as T),
    });
    if (saved) _settle();
    final data = response.data is Map ? response.data['data'] : null;
    apply({..._json, if (data is Map) ...data});
    // The server has logged this change; show it if the history is open.
    unawaited(timeline.refreshIfOpened());
  }

  // ── Stage ────────────────────────────────────────────────────────────────

  Future<void> chooseStage() async {
    if (isBusy) return;
    if (stages.isEmpty) {
      isChangingStage.value = true;
      await _loadStages();
      isChangingStage.value = false;
      if (stages.isEmpty) {
        AppNotification.error('Could not load the stages. Try again.');
        return;
      }
    }
    final current = record.value;
    if (current == null || isClosed) return;
    final choice = await showCrmStageSheet(
      stages: stages.toList(),
      current: statusOf(current),
      lostReasons: crm.lostReasons,
    );
    if (choice == null || isClosed) return;
    await changeStage(
      choice.stage,
      lostReason: choice.lostReason,
      lostNotes: choice.lostNotes,
    );
  }

  /// Whether the stage was changed.
  Future<bool> changeStage(
    CrmStatus stage, {
    String? lostReason,
    String? lostNotes,
  }) async {
    if (isBusy || record.value == null) return false;
    final problem = stageError(
      stage,
      lostReason: lostReason,
      lostNotes: lostNotes,
    );
    if (problem != null) {
      AppNotification.error(problem);
      return false;
    }
    if (checkStaleAndBlock()) return false;
    isChangingStage.value = true;
    try {
      await _update(
        stagePayload(stage, lostReason: lostReason, lostNotes: lostNotes),
      );
      AppNotification.success('Stage changed to ${stage.name}');
      return true;
    } catch (error) {
      if (!handleVersionConflict(error)) {
        AppNotification.error(crmErrorText(error));
      }
      return false;
    } finally {
      isChangingStage.value = false;
    }
  }

  // ── Owner ────────────────────────────────────────────────────────────────

  Future<void> chooseOwner() async {
    if (isBusy) return;
    if (isDirty.value) {
      AppNotification.warning('Save your changes before reassigning.');
      return;
    }
    isReassigning.value = true;
    final List<User> users;
    try {
      users = await crm.crmUsers();
    } catch (error) {
      AppNotification.error(crmErrorText(error));
      return;
    } finally {
      isReassigning.value = false;
    }
    if (isClosed) return;
    await Get.bottomSheet(
      UserPickerSheet(
        users: users,
        isLoading: false,
        title: 'Reassign to',
        onSelected: (picked, displayName) {
          // The sheet answers with the email, which need not be the user id.
          final user = users.firstWhereOrNull((u) => u.email == picked);
          reassign(user?.id ?? picked, displayName);
        },
      ),
      isScrollControlled: true,
    );
  }

  /// Gives the record to [user]. The person who gave it away often may not
  /// read it any more; the form then closes.
  Future<void> reassign(String user, String displayName) async {
    if (isBusy || record.value == null) return;
    if (user == ownerOf(record.value as T) || checkStaleAndBlock()) return;
    isReassigning.value = true;
    try {
      await _update({ownerField: user});
      userNames[user] = displayName;
      try {
        final response = await crm.get(doctype, name);
        final data = response.data is Map ? response.data['data'] : null;
        if (data is Map) apply(Map<String, dynamic>.from(data));
      } catch (error) {
        if (crmNoAccess(error) && !isClosed) {
          isDirty.value = false;
          Get.back();
        }
      }
      AppNotification.success('Reassigned to $displayName');
    } catch (error) {
      if (handleVersionConflict(error)) return;
      AppNotification.error(crmErrorText(error));
    } finally {
      isReassigning.value = false;
    }
  }
}
