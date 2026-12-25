import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_edit_scaffold.dart';
import 'package:multimax/app/modules/crm/widgets/crm_field_input.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_formatting_warning.dart';
import 'package:multimax/app/modules/global_widgets/doc_picker_field.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';

class CrmTaskFormScreen extends GetView<CrmTaskFormController> {
  const CrmTaskFormScreen({super.key});

  @override
  Widget build(BuildContext context) => CrmEditScaffold<CrmTask>(
    controller: controller,
    details: (context, task) => [
      DocSectionCard(
        title: 'Details',
        children: controller.isEditable ? _inputs(context) : _rows(task!),
      ),
    ],
  );

  List<Widget> _rows(CrmTask task) {
    final due = task.dueDate;
    final kind = controller.openableReference;
    return [
      for (final (label, value) in [
        ('Title', task.title),
        ('Status', task.status),
        ('Priority', task.priority),
        ('Assigned to', controller.ownerLabel(task.assignedTo)),
        ('Due', due == null ? '' : crmTimeLabel(due, dateOnly: task.allDay)),
        ('Description', controller.value('description')),
        ('About', controller.customer.value),
      ])
        if (value.isNotEmpty) CrmDetailRow(label: label, value: value),
      if (kind != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton.icon(
            onPressed: controller.openReference,
            icon: const Icon(Icons.open_in_new),
            label: Text('Open $kind'),
          ),
        ),
    ];
  }

  List<Widget> _inputs(BuildContext context) => [
    CrmFieldInput(
      controller: controller,
      field: CrmTaskFormController.titleField,
    ),
    const SizedBox(height: 12),
    _due(context),
    const SizedBox(height: 12),
    Obx(
      () => DocPickerField(
        label: 'Assigned to',
        icon: Icons.person_outline,
        value: controller.ownerLabel(controller.value('assigned_to')),
        placeholder: controller.isLoadingUsers.value
            ? 'Loading people…'
            : 'Nobody',
        trailingIcon: controller.isLoadingUsers.value
            ? Icons.hourglass_empty
            : Icons.chevron_right,
        onTap: controller.chooseAssignee,
      ),
    ),
    const SizedBox(height: 12),
    CrmFieldInput(
      controller: controller,
      field: CrmTaskFormController.statusField,
    ),
    const SizedBox(height: 12),
    CrmFieldInput(
      controller: controller,
      field: CrmTaskFormController.priorityField,
    ),
    const SizedBox(height: 12),
    CrmFieldInput(
      controller: controller,
      field: CrmTaskFormController.descriptionField,
    ),
    Obx(
      () => controller.losesFormatting
          ? const Padding(
              padding: EdgeInsets.only(top: 8),
              child: CrmFormattingWarning(),
            )
          : const SizedBox.shrink(),
    ),
  ];

  Widget _due(BuildContext context) => Obx(() {
    final day = controller.value('due_day');
    final time = controller.value('due_time');
    final allDay = controller.record.value?.allDay ?? false;
    return Row(
      children: [
        Expanded(
          child: Column(
            children: [
              DocPickerField(
                label: 'Due date',
                icon: Icons.event_outlined,
                value: crmDateLabel(day),
                placeholder: 'No date',
                trailingIcon: Icons.edit_calendar_outlined,
                onTap: () => _pickDay(context, day),
              ),
              const SizedBox(height: 12),
              DocPickerField(
                label: 'Due time',
                icon: Icons.schedule,
                value: time,
                placeholder: allDay && day.isNotEmpty ? 'All day' : 'No time',
                onTap: () => _pickTime(context, time),
              ),
            ],
          ),
        ),
        if (day.isNotEmpty || time.isNotEmpty)
          IconButton(
            tooltip: 'Clear due date',
            icon: const Icon(Icons.close),
            onPressed: controller.clearDue,
          ),
      ],
    );
  });

  Future<void> _pickDay(BuildContext context, String day) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(day) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      controller.setValue('due_day', DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _pickTime(BuildContext context, String time) async {
    final parts = time.split(':').map(int.tryParse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: parts.length == 2 && !parts.contains(null)
          ? TimeOfDay(hour: parts[0]!, minute: parts[1]!)
          : const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) {
      String two(int value) => '$value'.padLeft(2, '0');
      controller.setValue(
        'due_time',
        '${two(picked.hour)}:${two(picked.minute)}',
      );
    }
  }
}
