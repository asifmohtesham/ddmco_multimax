import 'package:multimax/app/data/utils/formatting_helper.dart';

/// "Open too long" quick filter on the POS Upload list
/// (docs/pos_upload_open_age.md).
///
/// Open is any status but [closedStatuses]; a blank status is Pending. Age is
/// whole days from the upload's `date` to today, and the filter keeps uploads
/// whose age is more than the chosen number of days.
abstract final class PosUploadOpenAge {
  /// The list's `activeFilters` key holding the number of days. The app turns
  /// it into server filters; it is never sent as a field name.
  static const filterKey = 'open_older_than_days';

  /// A starting point, not a business rule: users pick another in the chip.
  static const defaultDays = 30;

  static const dayChoices = [7, 14, 30, 60, 90];

  static const closedStatuses = ['Delivered', 'Completed', 'Cancelled'];

  static String label(int days) => 'Open > $days days';

  /// The day an upload must be dated before to be more than [days] old.
  static DateTime cutoff(DateTime today, int days) =>
      DateTime(today.year, today.month, today.day - days);

  /// Server filters for [days], keyed so they never replace the list's own
  /// `status` and `date` filters: each value is a full Frappe tuple, which
  /// `ApiProvider.getDocumentList` passes through as is.
  static Map<String, dynamic> serverFilters(int days, DateTime today) => {
    'open_age_status': ['POS Upload', 'status', 'not in', closedStatuses],
    'open_age_date': [
      'POS Upload',
      'date',
      '<',
      FormattingHelper.formatDate(cutoff(today, days)),
    ],
  };

  /// Whole days from [date] (`yyyy-MM-dd`) to [today], or null if [date] is
  /// not a date.
  static int? ageInDays(String date, DateTime today) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return null;
    final from = DateTime.utc(parsed.year, parsed.month, parsed.day);
    final to = DateTime.utc(today.year, today.month, today.day);
    return to.difference(from).inDays;
  }
}

/// Count and total amount of every upload the quick filter matches, not only
/// the loaded page.
class PosUploadOpenAgeTotals {
  const PosUploadOpenAgeTotals({required this.count, required this.amount});

  /// Sums `total_amount` over [rows]; a missing amount counts as 0.
  factory PosUploadOpenAgeTotals.fromRows(Iterable<Object?> rows) {
    var count = 0;
    var amount = 0.0;
    for (final row in rows) {
      if (row is! Map) continue;
      count++;
      final value = row['total_amount'];
      if (value is num) amount += value;
    }
    return PosUploadOpenAgeTotals(count: count, amount: amount);
  }

  final int count;
  final double amount;
}
