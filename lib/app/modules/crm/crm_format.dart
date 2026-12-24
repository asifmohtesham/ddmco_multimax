import 'package:intl/intl.dart';

/// `2026-12-25` as `25 Dec 2026`; anything else unchanged.
String crmDateLabel(String value) {
  final date = DateTime.tryParse(value);
  return date == null ? value : DateFormat('d MMM yyyy').format(date);
}

/// `25 Dec 2026, 09:30`, or without the time.
String crmTimeLabel(DateTime time, {bool dateOnly = false}) =>
    DateFormat(dateOnly ? 'd MMM yyyy' : 'd MMM yyyy, HH:mm').format(time);

/// `15,000` or `15,000.5`, with [currency] in front when there is one.
String crmAmount(double value, [String currency = '']) =>
    '$currency ${NumberFormat('#,##0.##').format(value)}'.trim();
