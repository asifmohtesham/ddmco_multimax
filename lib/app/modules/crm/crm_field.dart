import 'package:flutter/material.dart';
import 'package:multimax/app/data/models/crm_json.dart';

enum CrmFieldKind {
  text,
  link,
  number,
  date,

  /// A stage a new record can start in.
  stage,

  /// One of a fixed list.
  option,
}

/// One editable field of a lead or deal form. Its value is held as text.
class CrmField {
  const CrmField(
    this.key,
    this.label,
    this.icon, {
    this.kind = CrmFieldKind.text,
    this.linkDoctype = '',
    this.keyboard,
    this.capitalization = TextCapitalization.none,
    this.required = false,
    this.options = const [],
    this.lines = 1,
  });

  const CrmField.link(this.key, this.label, this.icon, this.linkDoctype)
    : kind = CrmFieldKind.link,
      keyboard = null,
      capitalization = TextCapitalization.none,
      required = false,
      options = const [],
      lines = 1;

  /// The fieldname on the server.
  final String key;
  final String label;
  final IconData icon;
  final CrmFieldKind kind;
  final String linkDoctype;
  final TextInputType? keyboard;
  final TextCapitalization capitalization;
  final bool required;

  /// The choices of an [CrmFieldKind.option].
  final List<String> options;

  /// Above 1, a text field that grows.
  final int lines;

  /// The text shown for [json]'s value. An unset number shows as blank.
  String read(Map<String, dynamic> json) {
    if (kind != CrmFieldKind.number) return crmText(json[key]);
    final value = crmDouble(json[key]);
    if (value == 0) return '';
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
  }

  /// What to send for [text].
  Object? write(String text) => switch (kind) {
    CrmFieldKind.number => double.tryParse(text.replaceAll(',', '')) ?? 0,
    CrmFieldKind.date => text.isEmpty ? null : text,
    _ => text,
  };

  /// What is wrong with [text], or null.
  String? error(String text) {
    if (required && text.isEmpty) return '$label is required';
    if (kind == CrmFieldKind.number &&
        text.isNotEmpty &&
        double.tryParse(text.replaceAll(',', '')) == null) {
      return '$label must be a number';
    }
    return null;
  }
}
