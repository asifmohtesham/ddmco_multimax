import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_activity_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_notes_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doc_picker_field.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';
import 'package:multimax/app/modules/global_widgets/option_picker_sheet.dart';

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
    final tabs = _tabs(record);

    return PopScope(
      canPop: !isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.confirmDiscard();
      },
      child: DefaultTabController(
        // A new record gains its tabs once it is saved.
        key: ValueKey(tabs.length),
        length: tabs.length,
        child: Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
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
                  bottom: tabs.length == 1
                      ? null
                      : TabBar(
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          tabs: [for (final tab in tabs) Tab(text: tab.$1)],
                        ),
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
                : TabBarView(
                    children: [
                      Builder(
                        builder: (context) => CrmFormTab(
                          children: _details(context, record, editable),
                        ),
                      ),
                      for (final tab in tabs.skip(1)) tab.$2,
                    ],
                  ),
          ),
        ),
      ),
    );
  });

  /// The tabs beside Details, which a saved record has.
  List<(String, Widget)> _tabs(T? record) => [
    ('Details', const SizedBox.shrink()),
    if (record != null) ...[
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
    ],
  ];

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
}

/// A value under its label, so that neither is squeezed at large text sizes.
class CrmDetailRow extends StatelessWidget {
  const CrmDetailRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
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
    _ => Obx(() {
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
              onTap: () => switch (field.kind) {
                CrmFieldKind.date => _pickDate(context, value),
                CrmFieldKind.stage => _pickStage(context, value),
                _ => _pickLink(),
              },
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

  void _pickStage(BuildContext context, String value) => showOptionPickerSheet(
    context,
    title: field.label,
    options: [
      for (final stage in controller.stages)
        if (!stage.isClosed) stage.name,
    ],
    selected: value,
    onSelected: (stage) => controller.setValue(field.key, stage),
  );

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
