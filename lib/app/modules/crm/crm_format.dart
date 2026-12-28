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

/// `Today`, `Tomorrow`, `Yesterday` or `Thu 31 Dec`, with the year when it is
/// not the one of [now].
String crmDayLabel(DateTime time, DateTime now) {
  // In UTC, so that a clock change does not make a day shorter.
  final days = DateTime.utc(
    time.year,
    time.month,
    time.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ => DateFormat(
      time.year == now.year ? 'EEE d MMM' : 'EEE d MMM yyyy',
    ).format(time),
  };
}

/// `Tomorrow, 10:00`, or without the time.
String crmDueLabel(DateTime time, DateTime now, {bool dateOnly = false}) =>
    dateOnly
    ? crmDayLabel(time, now)
    : '${crmDayLabel(time, now)}, ${DateFormat('HH:mm').format(time)}';

/// `2 days late` or `3 h late`.
String crmLateLabel(DateTime due, DateTime now) {
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(due.year, due.month, due.day)).inDays;
  if (days > 0) return '$days ${days == 1 ? 'day' : 'days'} late';
  final hours = now.difference(due).inHours;
  return '${hours < 1 ? 1 : hours} h late';
}
