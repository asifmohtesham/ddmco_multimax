import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/modules/crm/crm_edit_controller.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/global_widgets/doc_picker_field.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';
import 'package:multimax/app/modules/global_widgets/option_picker_sheet.dart';

/// The input for one field of a CRM form.
class CrmFieldInput extends StatelessWidget {
  const CrmFieldInput({
    super.key,
    required this.controller,
    required this.field,
    this.options,
  });

  final CrmEditController<dynamic> controller;
  final CrmField field;

  /// The choices, when only the caller knows them.
  final List<String>? options;

  @override
  Widget build(BuildContext context) => switch (field.kind) {
    CrmFieldKind.text || CrmFieldKind.number => TextField(
      controller: controller.inputFor(field.key),
      keyboardType: field.kind == CrmFieldKind.number
          ? const TextInputType.numberWithOptions(decimal: true)
          : field.keyboard,
      textCapitalization: field.capitalization,
      minLines: field.lines > 1 ? field.lines : null,
      maxLines: field.lines > 1 ? field.lines * 3 : 1,
      textInputAction: field.lines > 1
          ? TextInputAction.newline
          : TextInputAction.next,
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
                CrmFieldKind.stage ||
                CrmFieldKind.option => _pickOption(context, value),
                _ => _pickLink(),
              },
            ),
          ),
          if (value.isNotEmpty && field.kind != CrmFieldKind.option)
            IconButton(
              tooltip: 'Clear ${field.label}',
              icon: const Icon(Icons.close),
              onPressed: () => controller.setValue(field.key, ''),
            ),
        ],
      );
    }),
  };

  void _pickOption(BuildContext context, String value) => showOptionPickerSheet(
    context,
    title: field.label,
    options: options ?? field.options,
    selected: value,
    onSelected: (option) => controller.setValue(field.key, option),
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
