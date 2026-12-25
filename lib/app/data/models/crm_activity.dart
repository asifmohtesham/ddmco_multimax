import 'package:collection/collection.dart';
import 'package:multimax/app/core/utils/html_text.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/data/models/crm_task.dart';

/// One line of a lead's or deal's history, already worded for the screen.
class CrmActivity {
  const CrmActivity({
    required this.kind,
    this.at,
    this.owner = '',
    this.text = '',
  });

  /// creation, change, comment, email, attachment, note or call.
  final String kind;
  final DateTime? at;
  final String owner;
  final String text;

  /// The server words it as the end of "Sara created this lead".
  static String _sentence(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  /// Null for an entry type this app does not know.
  static CrmActivity? tryParse(Map<String, dynamic> json) {
    final data = json['data'];
    final map = data is Map ? data : const <dynamic, dynamic>{};
    final label = crmText(map['field_label']);
    final value = crmText(map['value']);
    final (String kind, String text)? worded = switch (json['activity_type']) {
      'creation' => ('creation', _sentence(crmText(data))),
      'changed' => (
        'change',
        '$label changed from ${crmText(map['old_value'])} to $value',
      ),
      'added' => ('change', '$label set to $value'),
      'removed' => ('change', '$label cleared'),
      'comment' => ('comment', htmlToPlainText(crmText(json['content']))),
      'communication' => (
        'email',
        crmFirst([
          crmText(map['subject']),
          htmlToSingleLine(crmText(map['content'])),
        ]),
      ),
      'attachment_log' => (
        'attachment',
        map['type'] == 'removed'
            ? 'Attachment removed: ${crmText(map['file_name'])}'
            : 'Attachment added: ${crmText(map['file_name'])}',
      ),
      'note' => (
        'note',
        'Note ${crmFirst([crmText(map['action']), 'added'])}: '
            '${crmText(map['title'])}',
      ),
      _ => null,
    };
    if (worded == null) return null;
    return CrmActivity(
      kind: worded.$1,
      at: crmDate(json['creation']),
      owner: crmText(json['owner']),
      text: worded.$2,
    );
  }

  factory CrmActivity.call(Map<String, dynamic> json) {
    final incoming = json['type'] == 'Incoming';
    return CrmActivity(
      kind: 'call',
      at: crmDate(json['start_time']) ?? crmDate(json['creation']),
      owner: crmText(json[incoming ? 'receiver' : 'caller']),
      text: incoming
          ? 'Incoming call from ${crmText(json['from'])}: ${crmText(json['status'])}'
          : 'Outgoing call to ${crmText(json['to'])}: ${crmText(json['status'])}',
    );
  }
}

/// The reply of `crm.api.activities.get_activities`:
/// `[activities, calls, notes, tasks, attachments]`. A deal's reply also
/// holds the history of the lead it came from.
class CrmTimeline {
  const CrmTimeline({
    this.activities = const [],
    this.notes = const [],
    this.tasks = const [],
  });

  factory CrmTimeline.fromMessage(Object? message) {
    if (message is! List) return const CrmTimeline();
    Object? part(int index) => index < message.length ? message[index] : null;

    final activities = [
      for (final row in crmRows(part(0))) ...[
        row,
        // Back-to-back entries by one person arrive folded into the first.
        ...crmRows(row['other_versions']),
        ...crmRows(row['other_notes']),
      ],
    ].map(CrmActivity.tryParse).nonNulls.toList();
    activities.addAll(crmRows(part(1)).map(CrmActivity.call));
    final undated = DateTime(0);
    // A stable sort: entries saved in the same second keep the server's order.
    mergeSort(
      activities,
      compare: (a, b) => (b.at ?? undated).compareTo(a.at ?? undated),
    );

    // A record linked twice, to the lead and to the deal, is listed once.
    final notes = {
      for (final row in crmRows(part(2))) '${row['name']}': CrmNote.fromJson(row),
    };
    final tasks = {
      for (final row in crmRows(part(3))) '${row['name']}': CrmTask.fromJson(row),
    };
    return CrmTimeline(
      activities: activities,
      notes: notes.values.toList(),
      tasks: tasks.values.toList(),
    );
  }

  final List<CrmActivity> activities;
  final List<CrmNote> notes;
  final List<CrmTask> tasks;
}
