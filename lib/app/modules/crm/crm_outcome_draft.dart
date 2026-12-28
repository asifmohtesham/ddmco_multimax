import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';

/// What the user is recording about one call or chat with a lead: how it went,
/// a note and the next follow-up. The lead layouts draw it differently and
/// save it the same way.
///
/// Saved in the order call log, note, follow-up. What is saved stays saved when
/// a later part fails, and saving again sends only the rest.
class CrmOutcomeDraft {
  CrmOutcomeDraft({
    required this.outcome,
    required this.timeline,
    required this.me,
    required this.followUpTitle,
    this.asksAssignee = false,
  }) : assignee = me.obs {
    timeline.ensureLoaded();
    if (isCall) _findNumber();
  }

  final CrmContactOutcome outcome;
  final CrmTimelineController timeline;
  final String me;
  final String followUpTitle;

  /// Whether the follow-up may well be for somebody else.
  final bool asksAssignee;

  // The form may still be on its way out when the draft is done with, so
  // these are left to the garbage collector.
  final text = TextEditingController();
  final number = TextEditingController();

  final status = RxnString();
  final due = Rxn<DateTime>();
  final RxString assignee;
  final asksNumber = false.obs;

  /// Asked one at a time: whether it is still about how the call went.
  late final asksHow = isCall.obs;

  /// Whether the user can go back to that question.
  bool get canAskAgain =>
      isCall &&
      !asksHow.value &&
      outcome.sentStatus.value == null &&
      !isSaving.value;

  final isSaving = false.obs;
  final error = RxnString();

  /// The call and the note are saved; the follow-up is not.
  final hasFollowUpFailed = false.obs;

  /// The new time is saved; only finishing the old follow-up is left.
  final isDueSaved = false.obs;

  final _finishChoice = Rxn<bool>();
  final _handled = Rxn<CrmTask>();

  /// Set by the first save, also when there is no follow-up to handle: one
  /// that shows up later was never offered to the user.
  final _isDecided = false.obs;

  bool get isCall => outcome.isCall;

  /// Nobody was reached, so the follow-up is another try.
  bool get isRetry => isCall && status.value != null && !_isAnswered;
  bool get _isAnswered => status.value == CrmContactOutcome.statuses.keys.first;

  /// The follow-up this contact was probably for.
  CrmTask? get current => _isDecided.value
      ? _handled.value
      : dueFollowUp(timeline.timeline.value.tasks, me, outcome.startedAt);

  /// Reaching the customer finishes the follow-up, unless the user says
  /// otherwise. If not finished, it moves to the new time.
  bool get finishes =>
      current != null && (_finishChoice.value ?? (!isCall || _isAnswered));
  set finishes(bool value) => _finishChoice.value = value;

  bool get moves => current != null && !finishes;

  bool get hasUnsavedText =>
      text.text.trim().isNotEmpty && !outcome.isNoteSaved.value;

  Future<void> _findNumber() async {
    asksNumber.value = (await outcome.ownNumber()).isEmpty;
  }

  void choose(String value) {
    if (outcome.sentStatus.value != null || isSaving.value) return;
    status.value = value;
    _finishChoice.value = null;
    error.value = null;
  }

  /// What stops the call from being logged, or null.
  String? get problem {
    if (isCall && status.value == null) return 'Choose how the call went';
    if (isCall && asksNumber.value && number.text.trim().isEmpty) {
      return 'Enter your phone number';
    }
    if (!isCall && text.text.trim().isEmpty && due.value == null) {
      return 'Write a note or choose a follow-up';
    }
    return null;
  }

  /// Whether everything is saved.
  Future<bool> save() async {
    if (isSaving.value) return false;
    hasFollowUpFailed.value = false;
    error.value = problem;
    if (error.value != null) return false;
    isSaving.value = true;
    try {
      if (!_isDecided.value) {
        if (!timeline.isLoaded.value) {
          await timeline.load(silent: true);
          if (current != null) {
            // The user has not seen it yet, so it is theirs to decide.
            error.value =
                'There is already a follow-up: “${current!.title}”. '
                'Check it, then save again.';
            return false;
          }
        }
        // Held, because saving reads the tasks again.
        _handled.value = current;
        _isDecided.value = true;
      }
      if (isCall || text.text.trim().isNotEmpty) {
        error.value = await outcome.save(
          timeline,
          status: status.value ?? '',
          text: text.text,
          typedNumber: number.text,
        );
        if (error.value != null) return false;
      }
      error.value = await _saveFollowUp();
      hasFollowUpFailed.value = error.value != null;
      return error.value == null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<String?> _saveFollowUp() async {
    final task = current;
    final time = due.value;
    if (time != null && !isDueSaved.value) {
      final problem = moves
          ? await timeline.moveTask(task!, time)
          : await timeline.addFollowUp(
              title: followUpTitle,
              due: time,
              assignedTo: assignee.value,
            );
      if (problem != null) return problem;
      isDueSaved.value = true;
    }
    return task != null && finishes ? timeline.tickTask(task, true) : null;
  }
}
