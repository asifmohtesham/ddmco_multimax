import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_field_input.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';

/// The fields of a lead or deal: inputs while it is edited, else the filled-in
/// values.
class CrmRecordFields extends StatelessWidget {
  const CrmRecordFields({super.key, required this.controller});

  final CrmRecordFormController<dynamic> controller;

  @override
  Widget build(BuildContext context) => Obx(
    () => DocSectionCard(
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
          : _readOnly(),
    ),
  );

  List<Widget> _readOnly() {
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
}
