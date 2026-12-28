import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/enums/save_result.dart';
import 'package:multimax/app/data/mixins/optimistic_locking_mixin.dart';
import 'package:multimax/app/data/models/user_model.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';
import 'package:multimax/app/modules/global_widgets/user_picker_sheet.dart';

/// Reads one CRM record, edits it as text values and saves what changed.
abstract class CrmEditController<T> extends GetxController
    with OptimisticLockingMixin {
  final CrmProvider crm = Get.find<CrmProvider>();

  String get doctype;

  /// Lower case, for messages.
  String get noun;

  /// The fields offered now; a new record may ask for others.
  List<CrmField> get fields;

  T parse(Map<String, dynamic> json);
  String titleOf(T record);
  String statusOf(T record);
  String modifiedOf(T record);

  /// What a new record starts with; it does not count as typed.
  Map<String, String> get newValues => const {};

  /// What else stops a save, or null.
  String? problem() => null;

  /// Creates the record from the filled-in [values]; returns its name.
  Future<String> create(Map<String, dynamic> values);

  String name = '';
  final mode = 'view'.obs;
  final record = Rxn<T>();
  final userNames = <String, String>{}.obs;
  final isLoading = true.obs;
  final isSaving = false.obs;
  final isDirty = false.obs;
  final saveResult = SaveResult.idle.obs;
  final loadError = RxnString();

  final _values = <String, String>{}.obs;
  final _original = <String, String>{};
  final _inputs = <String, TextEditingController>{};
  Map<String, dynamic> _json = const {};

  bool get isNew => mode.value == 'new';
  bool get isEditable => mode.value != 'view';

  /// One change at a time, or the second would carry an outdated version.
  bool get isBusy => isSaving.value;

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
      _original.addAll(newValues);
      _values.addAll(newValues);
      isLoading.value = false;
    } else {
      load();
    }
    _loadUserNames();
  }

  /// The page this form is on, set by the page itself.
  Route<dynamic>? page;

  /// Takes the form off the page stack and leaves the pages above it. Open
  /// sheets and dialogs close. Unsaved text is not asked about.
  void leave() {
    isDirty.value = false;
    final page = this.page;
    if (page == null || !page.isActive) return;
    Get.until((route) => route is! PopupRoute);
    if (page.isCurrent) {
      Get.back();
    } else {
      page.navigator?.removeRoute(page);
    }
  }

  final _closed = Completer<void>();

  /// Completes when the form has left the page stack.
  Future<void> get closed => _closed.future;

  @override
  void onClose() {
    _closed.complete();
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.onClose();
  }

  // Without the names the form shows user ids.
  Future<void> _loadUserNames() async {
    try {
      for (final user in await crm.crmUsers()) {
        userNames[user.id] = user.name;
      }
    } catch (_) {}
  }

  String ownerLabel(String user) => userNames[user] ?? user;

  /// Lets the user choose a person with a CRM role; [busy] shows the wait.
  Future<void> pickUser({
    required String title,
    required RxBool busy,
    required void Function(String user, String displayName) onPicked,
  }) async {
    if (busy.value) return;
    busy.value = true;
    final List<User> users;
    try {
      users = await crm.crmUsers();
    } catch (error) {
      AppNotification.error(crmErrorText(error));
      return;
    } finally {
      busy.value = false;
    }
    if (isClosed) return;
    await Get.bottomSheet(
      UserPickerSheet(
        users: users,
        isLoading: false,
        title: title,
        onSelected: (picked, displayName) {
          // The sheet answers with the email, which need not be the user id.
          final user = users.firstWhereOrNull((u) => u.email == picked);
          final id = user?.id ?? picked;
          userNames[id] = displayName;
          onPicked(id, displayName);
        },
      ),
      isScrollControlled: true,
    );
  }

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

  /// The form's text for each of [json]'s editable values.
  Map<String, String> readValues(Map<String, dynamic> json) => {
    for (final field in fields) field.key: field.read(json),
  };

  /// What to send for the values that [changed].
  Map<String, dynamic> writeValues(Set<String> changed) => {
    for (final field in fields)
      if (changed.contains(field.key))
        field.key: field.write(value(field.key).trim()),
  };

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
      final gone = error is DioException && error.response?.statusCode == 404;
      final text = gone ? 'This $noun no longer exists' : crmErrorText(error);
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
    // Trimmed, as typed text is: spaces in old data are not a change.
    final fresh = readValues(
      json,
    ).map((key, value) => MapEntry(key, value.trim()));
    _original.addAll(fresh);
    for (final entry in fresh.entries) {
      setValue(entry.key, typed[entry.key] ?? entry.value);
    }
    _updateDirty();
  }

  @override
  Future<void> reloadDocument() async {
    if (await load()) isStale.value = false;
    await afterReload();
  }

  // ── Editing ──────────────────────────────────────────────────────────────

  void edit() {
    if (mode.value == 'view' && record.value != null) mode.value = 'edit';
  }

  /// Whether closing the form would drop something typed.
  bool get hasUnsavedText => isDirty.value;

  /// Whether the form offers Edit now.
  bool get canEdit => mode.value == 'view' && record.value != null;

  /// Whether Back closes the form. Otherwise [goBack] decides.
  bool get canLeave => !isDirty.value;
  void goBack() => confirmDiscard();

  /// Drops what was typed and shows the record again.
  void revert() {
    for (final key in _values.keys.toList()) {
      setValue(key, _original[key] ?? '');
    }
    mode.value = 'view';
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
    final changes = writeValues({..._changedKeys()});
    if (!isNew && changes.isEmpty) {
      mode.value = 'view';
      return;
    }
    // Typing goes on during a slow save; only what is sent counts as saved.
    final sent = {for (final key in _values.keys) key: value(key).trim()};
    isSaving.value = true;
    try {
      if (isNew) {
        name = await create(changes);
        // From here the record exists: another Save must not make a second.
        _settle(sent);
        mode.value = isDirty.value ? 'edit' : 'view';
        await load();
      } else {
        await sendUpdate(changes, saved: sent);
        mode.value = isDirty.value ? 'edit' : 'view';
      }
      saveResult.value = SaveResult.success;
      AppNotification.success('Saved');
    } catch (error) {
      // A record that is not saved yet has no version to conflict with.
      if (!isNew && handleVersionConflict(error)) return;
      saveResult.value = SaveResult.error;
      AppNotification.error(
        isNew ? crmCreateErrorText(error) : crmErrorText(error),
      );
    } finally {
      isSaving.value = false;
    }
  }

  void _settle(Map<String, String> saved) {
    _original.addAll(saved);
    _updateDirty();
  }

  /// Runs when the server's copy was read or changed again.
  Future<void> afterReload() async {}

  /// Sends [changes] with the version that was read. [saved] is the
  /// text they were made from, which then no longer counts as unsaved.
  Future<void> sendUpdate(
    Map<String, dynamic> changes, {
    Map<String, String>? saved,
  }) async {
    final response = await crm.update(doctype, name, {
      ...changes,
      'modified': modifiedOf(record.value as T),
    });
    if (saved != null) _settle(saved);
    final data = response.data is Map ? response.data['data'] : null;
    apply({..._json, if (data is Map) ...data});
    unawaited(afterReload());
  }
}
