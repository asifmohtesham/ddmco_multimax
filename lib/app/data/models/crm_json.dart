/// Tolerant readers for Frappe CRM rows: a missing field, a null or a number
/// sent as text must never break a screen.
library;

String crmText(Object? value) => value?.toString() ?? '';

bool crmBool(Object? value) => value == 1 || value == true || value == '1';

double crmDouble(Object? value) => switch (value) {
  final num number => number.toDouble(),
  final String text => double.tryParse(text) ?? 0,
  _ => 0,
};

/// The server's own clock time, unconverted, as elsewhere in the app.
DateTime? crmDate(Object? value) => DateTime.tryParse(crmText(value));

/// The first of [values] that is not blank.
String crmFirst(Iterable<String> values) =>
    values.firstWhere((v) => v.trim().isNotEmpty, orElse: () => '');

List<Map<String, dynamic>> crmRows(Object? value) => [
  if (value is List)
    for (final row in value)
      if (row is Map) Map<String, dynamic>.from(row),
];
