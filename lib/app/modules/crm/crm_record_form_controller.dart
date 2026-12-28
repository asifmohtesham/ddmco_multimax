import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_edit_controller.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_call_outcome_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_sheet.dart';

/// A lead or a deal: what [CrmEditController] does, plus its stage, its owner
/// and its history.
abstract class CrmRecordFormController<T> extends CrmEditController<T> {
  String get ownerField;
  String ownerOf(T record);

  /// The number to call, or empty.
  String phoneOf(T record);

  final stages = <CrmStatus>[].obs;
  final isChangingStage = false.obs;
  final isReassigning = false.obs;

  /// First used by a tab of a saved record, when [name] is known.
  late final timeline = CrmTimelineController(doctype: doctype, name: name);

  late final contact = CrmContactLauncher(onReturn: onContactReturn);

  /// Asks how the call or chat went.
  void onContactReturn(CrmContactOutcome outcome) =>
      showCrmCallOutcomeSheet(outcome, timeline);

  ContactTarget contactTarget(T record) =>
      ContactTarget(doctype: doctype, name: name, number: phoneOf(record));

  @override
  bool get isBusy =>
      super.isBusy || isChangingStage.value || isReassigning.value;

  @override
  void onInit() {
    super.onInit();
    _loadStages();
  }

  @override
  void onClose() {
    contact.dispose();
    super.onClose();
  }

  // Without the stages the form still works; the stage sheet asks again.
  Future<void> _loadStages() async {
    try {
      stages.assignAll(await crm.statuses(doctype));
    } catch (_) {}
  }

  CrmStatus? stageOf(String status) =>
      stages.firstWhereOrNull((stage) => stage.name == status);

  /// The server logs every change; show it if the history is open.
  @override
  Future<void> afterReload() => timeline.refreshIfOpened();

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
      await sendUpdate(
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
    await pickUser(
      title: 'Reassign to',
      busy: isReassigning,
      onPicked: reassign,
    );
  }

  /// Gives the record to [user]. The person who gave it away often may not
  /// read it any more; the form then closes.
  Future<void> reassign(String user, String displayName) async {
    if (isBusy || record.value == null) return;
    if (user == ownerOf(record.value as T) || checkStaleAndBlock()) return;
    isReassigning.value = true;
    try {
      await sendUpdate({ownerField: user});
      try {
        final response = await crm.get(doctype, name);
        final data = response.data is Map ? response.data['data'] : null;
        if (data is Map) apply(Map<String, dynamic>.from(data));
      } catch (error) {
        if (crmNoAccess(error) && !isClosed) {
          leave();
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
