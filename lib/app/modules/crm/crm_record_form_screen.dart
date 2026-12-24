import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doc_detail_row.dart';
import 'package:multimax/app/modules/global_widgets/doc_picker_field.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';

/// The form shared by leads and deals.
class CrmRecordFormScreen<T> extends StatelessWidget {
  const CrmRecordFormScreen({super.key, required this.controller});

  final CrmRecordFormController<T> controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    // Read here, not in headerSliverBuilder: that runs after this builder
    // has returned, so Obx would not notice a change.
    final record = controller.record.value;
    final isNew = controller.isNew;
    final isDirty = controller.isDirty.value;
    final isSaving = controller.isSaving.value;
    final saveResult = controller.saveResult.value;
    final canEdit = controller.mode.value == 'view' && record != null;
    final editable = controller.isEditable;
    final loading = controller.isLoading.value;
    final error = controller.loadError.value;

    return PopScope(
      canPop: !isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.confirmDiscard();
      },
      child: Scaffold(
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: DocTypeFormHeader(
                title: isNew
                    ? 'New ${controller.noun}'
                    : record == null
                    ? controller.name
                    : controller.titleOf(record),
                docType: controller.doctype,
                statusLabel: record == null
                    ? null
                    : controller.statusOf(record),
                canSave: isDirty,
                isSaving: isSaving,
                saveResult: saveResult,
                onSave: editable ? controller.save : null,
                onReload: isNew ? null : controller.reloadDocument,
                extraActions: [
                  if (canEdit)
                    DocTypeGuard(
                      doctype: controller.doctype,
                      permType: 'write',
                      child: IconButton(
                        tooltip: 'Edit',
                        onPressed: controller.edit,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ),
                ],
              ),
            ),
          ],
          body: loading
              ? const Center(child: CircularProgressIndicator())
              : !isNew && record == null
              ? Center(
                  child: FormEmptyState(
                    icon: Icons.cloud_off_outlined,
                    message: error ?? 'This no longer exists.',
                    action: OutlinedButton(
                      onPressed: controller.load,
                      child: const Text('Retry'),
                    ),
                  ),
                )
              : CrmFormTab(children: _details(context, record, editable)),
        ),
      ),
    );
  });

  List<Widget> _details(BuildContext context, T? record, bool editable) => [
    if (record != null) _stageAndOwner(context, record),
    DocSectionCard(
      title: 'Details',
      children: editable
          ? [
              for (final field in controller.fields) ...[
                CrmFieldInput(controller: controller, field: field),
                const SizedBox(height: 12),
              ],
            ]
          : _readOnly(context),
    ),
  ];

  List<Widget> _readOnly(BuildContext context) {
    final rows = [
      for (final field in controller.fields)
        if (controller.value(field.key).isNotEmpty)
          DocDetailRow(
            label: field.label,
            value: _shown(field, controller.value(field.key)),
          ),
    ];
    return rows.isEmpty ? [const Text('Nothing filled in yet.')] : rows;
  }

  static String _shown(CrmField field, String value) => switch (field.kind) {
    CrmFieldKind.number => NumberFormat('#,##0.##').format(
      double.tryParse(value) ?? 0,
    ),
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
        DocDetailRow(
          label: 'Owner',
          value: owner.isEmpty ? 'Nobody' : controller.ownerLabel(owner),
        ),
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
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// `2026-12-25` as `25 Dec 2026`; anything else unchanged.
String crmDateLabel(String value) {
  final date = DateTime.tryParse(value);
  return date == null ? value : DateFormat('d MMM yyyy').format(date);
}

/// A scrolling form body below the collapsing header.
class CrmFormTab extends StatelessWidget {
  const CrmFormTab({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverList.list(children: children),
        ),
      ],
    ),
  );
}

class CrmFieldInput extends StatelessWidget {
  const CrmFieldInput({
    super.key,
    required this.controller,
    required this.field,
  });

  final CrmRecordFormController<dynamic> controller;
  final CrmField field;

  @override
  Widget build(BuildContext context) => switch (field.kind) {
    CrmFieldKind.text || CrmFieldKind.number => TextField(
      controller: controller.inputFor(field.key),
      keyboardType: field.kind == CrmFieldKind.number
          ? const TextInputType.numberWithOptions(decimal: true)
          : field.keyboard,
      textCapitalization: field.capitalization,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: field.required ? '${field.label} *' : field.label,
        prefixIcon: Icon(field.icon, size: 20),
      ),
      onChanged: (text) => controller.setValue(field.key, text),
    ),
    CrmFieldKind.link || CrmFieldKind.date => Obx(() {
      final value = controller.value(field.key);
      final isDate = field.kind == CrmFieldKind.date;
      return Row(
        children: [
          Expanded(
            child: DocPickerField(
              label: field.label,
              icon: field.icon,
              value: isDate ? crmDateLabel(value) : value,
              trailingIcon: isDate
                  ? Icons.edit_calendar_outlined
                  : Icons.chevron_right,
              onTap: () => isDate ? _pickDate(context, value) : _pickLink(),
            ),
          ),
          if (value.isNotEmpty)
            IconButton(
              tooltip: 'Clear ${field.label}',
              icon: const Icon(Icons.close),
              onPressed: () => controller.setValue(field.key, ''),
            ),
        ],
      );
    }),
  };

  void _pickLink() => showLinkSearchSheet(
    doctype: field.linkDoctype,
    title: field.label,
    onSelected: (value) => controller.setValue(field.key, value),
  );

  Future<void> _pickDate(BuildContext context, String value) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(value) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      controller.setValue(field.key, DateFormat('yyyy-MM-dd').format(picked));
    }
  }
}
