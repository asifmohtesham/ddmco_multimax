import 'package:flutter/material.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_activity_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_edit_scaffold.dart';
import 'package:multimax/app/modules/crm/widgets/crm_field_input.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_notes_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/crm/widgets/crm_tasks_tab.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';

/// The form shared by leads and deals.
class CrmRecordFormScreen<T> extends StatelessWidget {
  const CrmRecordFormScreen({
    super.key,
    required this.controller,
    this.extraActions,
    this.extraSections,
  });

  final CrmRecordFormController<T> controller;

  /// Buttons after Change stage and Reassign.
  final List<Widget> Function(T record)? extraActions;

  /// Cards below the details.
  final List<Widget> Function(BuildContext context, T record)? extraSections;

  @override
  Widget build(BuildContext context) => CrmEditScaffold<T>(
    controller: controller,
    details: _details,
    tabs: _tabs,
  );

  List<(String, Widget)> _tabs(T record) => [
    (
      'Activity',
      CrmActivityTab(
        timeline: controller.timeline,
        ownerLabel: controller.ownerLabel,
      ),
    ),
    (
      'Notes',
      CrmNotesTab(
        timeline: controller.timeline,
        ownerLabel: controller.ownerLabel,
      ),
    ),
    (
      'Tasks',
      CrmTasksTab(
        timeline: controller.timeline,
        ownerLabel: controller.ownerLabel,
      ),
    ),
  ];

  List<Widget> _details(BuildContext context, T? record) => [
    if (record != null) _stageAndOwner(context, record),
    DocSectionCard(
      title: 'Details',
      children: controller.isEditable
          ? [
              for (final field in controller.fields) ...[
                CrmFieldInput(
                  controller: controller,
                  field: field,
                  options: field.kind == CrmFieldKind.stage
                      ? [
                          for (final stage in controller.stages)
                            if (!stage.isClosed) stage.name,
                        ]
                      : null,
                ),
                const SizedBox(height: 12),
              ],
            ]
          : _readOnly(context),
    ),
    if (record != null) ...?extraSections?.call(context, record),
  ];

  List<Widget> _readOnly(BuildContext context) {
    final rows = [
      for (final field in controller.fields)
        if (controller.value(field.key).isNotEmpty)
          CrmDetailRow(
            label: field.label,
            value: _shown(field, controller.value(field.key)),
          ),
    ];
    return rows.isEmpty ? [const Text('Nothing filled in yet.')] : rows;
  }

  static String _shown(CrmField field, String value) => switch (field.kind) {
    CrmFieldKind.number => crmAmount(double.tryParse(value) ?? 0),
    CrmFieldKind.date => crmDateLabel(value),
    _ => value,
  };

  Widget _stageAndOwner(BuildContext context, T record) {
    final status = controller.statusOf(record);
    final owner = controller.ownerOf(record);
    return DocSectionCard(
      title: 'Stage',
      children: [
        CrmStagePill(
          label: status.isEmpty ? 'No stage' : status,
          color: controller.stageOf(status)?.color ?? '',
        ),
        const SizedBox(height: 8),
        CrmDetailRow(
          label: 'Owner',
          value: owner.isEmpty ? 'Nobody' : controller.ownerLabel(owner),
        ),
        _contact(controller.contactTarget(record)),
        DocTypeGuard(
          doctype: controller.doctype,
          permType: 'write',
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AsyncFilledButton(
                  busy: controller.isChangingStage,
                  onPressed: controller.chooseStage,
                  icon: const Icon(Icons.flag_outlined),
                  label: 'Change stage',
                ),
                AsyncFilledButton(
                  busy: controller.isReassigning,
                  onPressed: controller.chooseOwner,
                  icon: const Icon(Icons.person_search_outlined),
                  label: 'Reassign',
                ),
                ...?extraActions?.call(record),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _contact(ContactTarget target) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: target.dialable.isEmpty
              ? null
              : () => controller.contact.call(target),
          icon: const Icon(Icons.call_outlined),
          label: const Text('Call'),
        ),
        OutlinedButton.icon(
          onPressed: whatsappNumber(target.number) == null
              ? null
              : () => controller.contact.whatsapp(target),
          icon: const Icon(Icons.chat_outlined),
          label: const Text('WhatsApp'),
        ),
      ],
    ),
  );
}
