import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/core/utils/html_text.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_edit_controller.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_open.dart';

/// A follow-up task. Its due time is held as `due_day` (`yyyy-MM-dd`) and
/// `due_time` (`HH:mm`), because the user chooses them one after the other.
class CrmTaskFormController extends CrmEditController<CrmTask> {
  static const titleField = CrmField(
    'title',
    'Title',
    Icons.task_alt,
    required: true,
    capitalization: TextCapitalization.sentences,
  );
  static const statusField = CrmField(
    'status',
    'Status',
    Icons.flag_outlined,
    kind: CrmFieldKind.option,
    options: CrmTask.statuses,
  );
  static const priorityField = CrmField(
    'priority',
    'Priority',
    Icons.priority_high,
    kind: CrmFieldKind.option,
    options: CrmTask.priorities,
  );
  static const descriptionField = CrmField(
    'description',
    'Description',
    Icons.notes,
    lines: 3,
    capitalization: TextCapitalization.sentences,
  );

  final isLoadingUsers = false.obs;

  /// The customer the task is about, or the record code when the name cannot
  /// be read.
  final customer = ''.obs;

  String _referenceDoctype = '';
  String _referenceDocname = '';

  /// Whether the record is the page below, so that Back already leads to it.
  bool _fromRecord = false;

  @override
  void onInit() {
    final args = Get.arguments;
    if (args is Map) {
      _referenceDoctype = crmText(args['reference_doctype']);
      _referenceDocname = crmText(args['reference_docname']);
      _fromRecord = args['from_record'] == true;
    }
    super.onInit();
  }

  @override
  Future<bool> load() async {
    final loaded = await super.load();
    if (loaded) unawaited(_loadCustomer());
    return loaded;
  }

  Future<void> _loadCustomer() async {
    final task = record.value;
    if (task == null || !task.hasReference) return;
    if (customer.value.isEmpty) customer.value = '…';
    final names = await crm.customerNames([task]);
    if (isClosed) return;
    final code = task.referenceDocname;
    customer.value = names[code] ?? code;
  }

  @override
  String get doctype => CrmProvider.task;

  @override
  String get noun => 'task';

  @override
  List<CrmField> get fields => const [
    titleField,
    statusField,
    priorityField,
    descriptionField,
  ];

  @override
  CrmTask parse(Map<String, dynamic> json) => CrmTask.fromJson(json);

  @override
  String titleOf(CrmTask record) => record.title;

  @override
  String statusOf(CrmTask record) => record.status;

  @override
  String modifiedOf(CrmTask record) => record.modified;

  bool get _isAllDay => record.value?.allDay ?? false;

  @override
  Map<String, String> get newValues => {
    'status': 'Todo',
    'priority': 'Medium',
    'assigned_to': me,
  };

  @override
  Map<String, String> readValues(Map<String, dynamic> json) {
    final task = CrmTask.fromJson(json);
    final due = task.dueDate;
    return {
      ...super.readValues(json),
      'description': htmlToPlainText(task.description),
      'assigned_to': task.assignedTo,
      'due_day': due == null ? '' : DateFormat('yyyy-MM-dd').format(due),
      'due_time': due == null || task.allDay
          ? ''
          : DateFormat('HH:mm').format(due),
    };
  }

  @override
  Map<String, dynamic> writeValues(Set<String> changed) {
    final day = value('due_day');
    final time = value('due_time');
    return {
      ...super.writeValues(changed),
      if (changed.contains('description'))
        'description': plainTextToHtml(value('description')),
      if (changed.contains('assigned_to')) 'assigned_to': value('assigned_to'),
      if (changed.contains('due_day') || changed.contains('due_time')) ...{
        'due_date': day.isEmpty
            ? null
            : '$day ${time.isEmpty ? '00:00' : time}:00',
        if (_isAllDay && time.isNotEmpty) 'all_day': 0,
      },
    };
  }

  @override
  String? problem() {
    final hasDay = value('due_day').isNotEmpty;
    final hasTime = value('due_time').isNotEmpty;
    if (hasTime && !hasDay) return 'Choose a date';
    if (hasDay && !hasTime && !_isAllDay) {
      return 'Choose a time to get a reminder';
    }
    return null;
  }

  /// Formatting made in Desk that saving the typed description would drop.
  bool get losesFormatting {
    final text = value('description').trim();
    final stored = record.value?.description ?? '';
    return htmlHasFormatting(stored) && text != htmlToPlainText(stored);
  }

  void clearDue() {
    setValue('due_day', '');
    setValue('due_time', '');
  }

  @override
  Future<String> create(Map<String, dynamic> values) async {
    final response = await crm.create(doctype, {
      for (final key in newValues.keys)
        if (value(key).isNotEmpty) key: value(key),
      if (_referenceDoctype.isNotEmpty && _referenceDocname.isNotEmpty) ...{
        'reference_doctype': _referenceDoctype,
        'reference_docname': _referenceDocname,
      },
      ...values,
    });
    return crmText(response.data['data']['name']);
  }

  void chooseAssignee() => pickUser(
    title: 'Assign to',
    busy: isLoadingUsers,
    onPicked: (user, _) => setValue('assigned_to', user),
  );

  // ── The record it is about ───────────────────────────────────────────────

  String get referenceName =>
      record.value?.referenceDocname ?? _referenceDocname;

  /// `lead` or `deal`, or null when there is nothing to open.
  String? get openableReference {
    final task = record.value;
    if (_fromRecord || task == null || !task.hasReference) return null;
    return switch (task.referenceDoctype) {
      CrmProvider.lead => 'lead',
      CrmProvider.deal => 'deal',
      _ => null,
    };
  }

  /// Takes the task's place: the record lists this task, and two task forms
  /// on top of each other would share one controller.
  Future<void> openReference() async {
    final kind = openableReference;
    if (kind == null || isBusy) return;
    if (isDirty.value) {
      AppNotification.warning('Save your changes first.');
      return;
    }
    final route = kind == 'lead'
        ? AppRoutes.CRM_LEAD_FORM
        : AppRoutes.CRM_DEAL_FORM;
    if (!await closeCrmForm(route) || isClosed) return;
    Get.offNamed(route, arguments: {'name': referenceName, 'mode': 'view'});
  }
}
