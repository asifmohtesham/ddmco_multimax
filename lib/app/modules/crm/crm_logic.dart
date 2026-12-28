import 'package:collection/collection.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/models/crm_task.dart';

/// Pure rules of the CRM module, kept free of widgets and requests.

bool _blank(Object? value) =>
    value == null || (value is String && value.trim().isEmpty);

/// A salesperson sees only the leads they own or are assigned, so a lead
/// created without its owner would vanish from the person who made it.
Map<String, dynamic> newLeadPayload({
  required String owner,
  required Map<String, dynamic> values,
}) => {
  'lead_owner': owner,
  for (final entry in values.entries)
    if (!_blank(entry.value)) entry.key: entry.value,
};

/// What is missing before [stage] can be saved, or null.
String? stageError(CrmStatus stage, {String? lostReason, String? lostNotes}) {
  if (!stage.isLost) return null;
  if (_blank(lostReason)) return 'Choose a reason';
  if (lostReason == 'Other' && _blank(lostNotes)) {
    return 'Add a note for "Other"';
  }
  return null;
}

Map<String, dynamic> stagePayload(
  CrmStatus stage, {
  String? lostReason,
  String? lostNotes,
  String? modified,
}) => {
  'status': stage.name,
  if (stage.isLost) ...{
    'lost_reason': lostReason,
    if (!_blank(lostNotes)) 'lost_notes': lostNotes!.trim(),
  },
  if (!_blank(modified)) 'modified': modified,
};

enum TaskBucket {
  overdue('Overdue'),
  today('Today'),
  upcoming('Upcoming'),
  noDate('No date');

  const TaskBucket(this.label);

  final String label;
}

TaskBucket bucketOf(CrmTask task, DateTime now) {
  final due = task.dueDate;
  if (due == null) return TaskBucket.noDate;
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(due.year, due.month, due.day);
  if (day.isBefore(today)) return TaskBucket.overdue;
  if (day.isAfter(today)) return TaskBucket.upcoming;
  return !task.allDay && due.isBefore(now)
      ? TaskBucket.overdue
      : TaskBucket.today;
}

/// [raw] as `wa.me` wants it: country code first, digits only. A ten-digit
/// number starting with 0 is a UAE local one. Null when it is too short to be
/// a phone number.
String? whatsappNumber(String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if ((digits.length == 9 || digits.length == 10) &&
      digits.startsWith('0')) {
    digits = '971${digits.substring(1)}';
  } else if (digits.length == 9 && digits.startsWith('5')) {
    // A mobile number whose leading zero a spreadsheet dropped.
    digits = '971$digits';
  }
  return digits.length < 8 || digits.startsWith('0') ? null : digits;
}

/// Open tasks, the earliest due first and those without a date last.
List<CrmTask> openTasks(Iterable<CrmTask> tasks) {
  final open = tasks.where((task) => !task.isClosed).toList();
  final never = DateTime(9999);
  // Stable: equal times keep the server's order.
  mergeSort(
    open,
    compare: (a, b) => (a.dueDate ?? never).compareTo(b.dueDate ?? never),
  );
  return open;
}

/// The follow-up of [user] that a call made at [now] was probably for: their
/// earliest open task that is late or due today.
CrmTask? dueFollowUp(Iterable<CrmTask> tasks, String user, DateTime now) =>
    openTasks(tasks).firstWhereOrNull(
      (task) =>
          task.assignedTo == user &&
          const {
            TaskBucket.overdue,
            TaskBucket.today,
          }.contains(bucketOf(task, now)),
    );

/// Four follow-up times to choose with one tap. Each has a time of day,
/// because the server reminds only about tasks with one. A call nobody
/// answered is worth trying again sooner.
List<({String label, DateTime at})> followUpPresets(
  DateTime now, {
  bool retry = false,
}) {
  DateTime day(int ahead, int hour) =>
      DateTime(now.year, now.month, now.day + ahead, hour);
  // The next full or half hour that is at least an hour away.
  final hour = now.add(const Duration(minutes: 60));
  final soon = DateTime(
    hour.year,
    hour.month,
    hour.day,
    hour.hour,
    hour.minute == 0
        ? 0
        : hour.minute <= 30
        ? 30
        : 60,
  );
  final afternoon = day(0, 16);
  final monday = day(8 - now.weekday, 10);
  String named(DateTime at) => DateFormat('EEE d MMM').format(at);
  final options = [
    if (retry && soon.day == now.day) (label: 'In an hour', at: soon),
    if (afternoon.isAfter(retry ? soon : now.add(const Duration(minutes: 30))))
      (label: 'Today', at: afternoon),
    (label: 'Tomorrow', at: day(1, 10)),
    (label: named(day(3, 10)), at: day(3, 10)),
    (label: 'Next Monday', at: monday),
    (label: named(day(7, 10)), at: day(7, 10)),
    (label: named(day(14, 10)), at: day(14, 10)),
  ];
  final seen = <DateTime>{};
  return options.where((option) => seen.add(option.at)).take(4).toList();
}
