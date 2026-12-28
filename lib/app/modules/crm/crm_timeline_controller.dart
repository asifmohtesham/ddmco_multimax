import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/core/utils/html_text.dart';
import 'package:multimax/app/data/models/crm_activity.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';

/// The history, notes and tasks of one lead or deal, read in one request.
/// Owned by that record's form, so two open records never share one.
class CrmTimelineController extends GetxController {
  CrmTimelineController({required this.doctype, required this.name});

  final String doctype;
  final String name;
  final CrmProvider crm = Get.find<CrmProvider>();

  final timeline = const CrmTimeline().obs;

  /// Whether [timeline] holds an answer from the server.
  final isLoaded = false.obs;
  final loadError = RxnString();
  final isSavingNote = false.obs;
  final isDeletingNote = false.obs;
  bool _asked = false;
  int _generation = 0;

  /// Reads the history once. The part that shows it asks for it.
  void ensureLoaded() {
    if (!_asked) load();
  }

  /// Reads the history again if it is on screen or was. Silent on failure:
  /// the user asked for something else, whose result they are reading.
  Future<void> refreshIfOpened() async {
    if (_asked) await load(silent: true);
  }

  Future<void> load({bool silent = false}) async {
    _asked = true;
    final generation = ++_generation;
    try {
      final fresh = await crm.timeline(name);
      if (generation != _generation) return;
      timeline.value = fresh;
      isLoaded.value = true;
      loadError.value = null;
    } catch (error) {
      if (generation != _generation) return;
      if (isLoaded.value) {
        if (!silent) AppNotification.error(crmErrorText(error));
      } else {
        loadError.value = crmErrorText(error);
      }
    }
  }

  void retry() {
    loadError.value = null;
    load();
  }

  CrmNote? _note(String? name) => name == null
      ? null
      : timeline.value.notes.firstWhereOrNull((note) => note.name == name);

  /// Reads the note again, so that the next save is made against the version
  /// described here and replaces it knowingly.
  Future<String> _conflictText(CrmNote? old, Object error) async {
    await load(silent: true);
    final now = _note(old?.name);
    if (now == null || now.modified == old?.modified) {
      return crmErrorText(error);
    }
    return 'Someone changed this note meanwhile. It now reads:\n'
        '${now.title}\n${now.plainText}\n'
        'Save again to replace that with your text.';
  }

  /// Creates a note, or changes the one called [name]. Returns what went
  /// wrong, or null.
  Future<String?> saveNote({
    String? name,
    required String title,
    required String text,
  }) async {
    if (isSavingNote.value) return 'Still saving';
    final body = text.trim();
    var heading = title.trim();
    if (heading.isEmpty && body.isEmpty) return 'Write something first';
    if (heading.isEmpty) {
      final firstLine = body.split('\n').first.trim();
      heading = String.fromCharCodes(firstLine.runes.take(60)).trim();
    }
    final existing = _note(name);
    final values = {
      if (heading != existing?.title) 'title': heading,
      // Unchanged text is left out: Desk may have formatted it.
      if (body != existing?.plainText) 'content': plainTextToHtml(body),
    };
    if (values.isEmpty) return null;
    isSavingNote.value = true;
    try {
      if (name == null) {
        await crm.create(CrmProvider.note, {
          ...values,
          'reference_doctype': doctype,
          'reference_docname': this.name,
        });
      } else {
        await crm.update(CrmProvider.note, name, {
          ...values,
          if (existing != null) 'modified': existing.modified,
        });
      }
      // Still saving until the list shows it: a second tap would send it again.
      await load();
      return null;
    } catch (error) {
      if (name == null) return crmCreateErrorText(error);
      return crmIsConflict(error)
          ? await _conflictText(existing, error)
          : crmErrorText(error);
    } finally {
      isSavingNote.value = false;
    }
  }

  /// Returns what went wrong, or null.
  Future<String?> deleteNote(String name) async {
    if (isDeletingNote.value) return 'Still deleting';
    isDeletingNote.value = true;
    try {
      await crm.delete(CrmProvider.note, name);
      await load();
      return null;
    } catch (error) {
      return crmErrorText(error);
    } finally {
      isDeletingNote.value = false;
    }
  }

  /// Tasks whose tick is being saved.
  final tickingTasks = <String>{}.obs;

  Future<void> setTaskDone(CrmTask task, bool done) async {
    final error = await tickTask(task, done);
    if (error != null) AppNotification.error(error);
  }

  /// Returns what went wrong, or null.
  Future<String?> tickTask(CrmTask task, bool done) async {
    if (!tickingTasks.add(task.name)) return 'Still saving';
    try {
      await crm.setTaskStatus(task, done: done);
      await load();
      return null;
    } catch (error) {
      return crmErrorText(error);
    } finally {
      tickingTasks.remove(task.name);
    }
  }

  // ── Follow-ups ───────────────────────────────────────────────────────────

  final isSavingFollowUp = false.obs;

  static String _stamp(DateTime due) =>
      DateFormat('yyyy-MM-dd HH:mm:00').format(due);

  /// Creates a task due at [due]. Returns what went wrong, or null.
  Future<String?> addFollowUp({
    required String title,
    required DateTime due,
    required String assignedTo,
  }) => _saveFollowUp(() async {
    final before = {for (final task in timeline.value.tasks) task.name};
    final canCompare = isLoaded.value;
    try {
      await crm.create(CrmProvider.task, {
        'title': title,
        'status': 'Todo',
        'priority': 'Medium',
        'assigned_to': assignedTo,
        'due_date': _stamp(due),
        'reference_doctype': doctype,
        'reference_docname': name,
      });
    } catch (error) {
      if (!crmMayBeDone(error)) return crmErrorText(error);
      // No answer: look for it, or a second try would remind twice.
      await load(silent: true);
      final arrived =
          canCompare &&
          timeline.value.tasks.any(
            (task) =>
                !before.contains(task.name) &&
                task.title == title &&
                task.dueDate == due,
          );
      return arrived ? null : crmCreateErrorText(error);
    }
    await load(silent: true);
    return null;
  });

  /// Gives [task] another due time. Only that is sent, so nobody's other
  /// change is overwritten. Returns what went wrong, or null.
  Future<String?> moveTask(CrmTask task, DateTime due) =>
      _saveFollowUp(() async {
        try {
          await crm.update(CrmProvider.task, task.name, {
            'due_date': _stamp(due),
            if (task.allDay) 'all_day': 0,
          });
        } catch (error) {
          return crmErrorText(error);
        }
        await load(silent: true);
        return null;
      });

  Future<String?> _saveFollowUp(Future<String?> Function() save) async {
    if (isSavingFollowUp.value) return 'Still saving';
    isSavingFollowUp.value = true;
    try {
      return await save();
    } finally {
      isSavingFollowUp.value = false;
    }
  }
}
