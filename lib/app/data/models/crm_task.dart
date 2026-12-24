import 'package:multimax/app/data/models/crm_json.dart';

/// A Frappe CRM `CRM Task`. Its server name is a number.
class CrmTask {
  const CrmTask({
    required this.name,
    this.title = '',
    this.status = '',
    this.priority = '',
    this.assignedTo = '',
    this.dueDate,
    this.allDay = false,
    this.description = '',
    this.referenceDoctype = '',
    this.referenceDocname = '',
    this.modified = '',
  });

  factory CrmTask.fromJson(Map<String, dynamic> json) => CrmTask(
    name: crmText(json['name']),
    title: crmText(json['title']),
    status: crmText(json['status']),
    priority: crmText(json['priority']),
    assignedTo: crmText(json['assigned_to']),
    dueDate: crmDate(json['due_date']),
    allDay: crmBool(json['all_day']),
    description: crmText(json['description']),
    referenceDoctype: crmText(json['reference_doctype']),
    referenceDocname: crmText(json['reference_docname']),
    modified: crmText(json['modified']),
  );

  static const statuses = ['Backlog', 'Todo', 'In Progress', 'Done', 'Canceled'];
  static const closedStatuses = ['Done', 'Canceled'];
  static const priorities = ['Low', 'Medium', 'High'];

  final String name;
  final String title;
  final String status;
  final String priority;
  final String assignedTo;

  /// The server's clock time.
  final DateTime? dueDate;

  /// Only newer Frappe CRM versions send this; false elsewhere.
  final bool allDay;

  /// HTML.
  final String description;
  final String referenceDoctype;
  final String referenceDocname;
  final String modified;

  bool get isClosed => closedStatuses.contains(status);
  bool get hasReference =>
      referenceDoctype.isNotEmpty && referenceDocname.isNotEmpty;
}
