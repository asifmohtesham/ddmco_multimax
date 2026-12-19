import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_open_age.dart';

void main() {
  final today = DateTime(2026, 12, 17, 15, 30);

  group('PosUploadOpenAge', () {
    test('cutoff: dated before it means older than the days', () {
      expect(PosUploadOpenAge.cutoff(today, 30), DateTime(2026, 11, 17));
      expect(PosUploadOpenAge.cutoff(today, 0), DateTime(2026, 12, 17));
      // Crosses a year.
      expect(PosUploadOpenAge.cutoff(DateTime(2026, 1, 10), 30),
          DateTime(2025, 12, 11));
    });

    test('server filters: open statuses and date before the cutoff', () {
      expect(PosUploadOpenAge.serverFilters(30, today), {
        'open_age_status': [
          'POS Upload',
          'status',
          'not in',
          ['Delivered', 'Completed', 'Cancelled'],
        ],
        'open_age_date': ['POS Upload', 'date', '<', '2026-11-17'],
      });
    });

    test('an upload on the cutoff day is not listed; a day older is', () {
      final cutoff = PosUploadOpenAge.cutoff(today, 30);
      expect(PosUploadOpenAge.ageInDays('2026-11-17', today), 30);
      expect(PosUploadOpenAge.ageInDays('2026-11-16', today), 31);
      expect(DateTime(2026, 11, 16).isBefore(cutoff), isTrue);
      expect(DateTime(2026, 11, 17).isBefore(cutoff), isFalse);
    });

    test('age in whole days, also across a DST-free year end', () {
      expect(PosUploadOpenAge.ageInDays('2026-12-17', today), 0);
      expect(PosUploadOpenAge.ageInDays('2025-06-19', today), 546);
      expect(PosUploadOpenAge.ageInDays('2026-12-17 08:00:00', today), 0);
      expect(PosUploadOpenAge.ageInDays('', today), isNull);
      expect(PosUploadOpenAge.ageInDays('not a date', today), isNull);
    });

    test('label', () {
      expect(PosUploadOpenAge.label(30), 'Open > 30 days');
      expect(PosUploadOpenAge.defaultDays, 30);
    });
  });

  group('PosUploadOpenAgeTotals.fromRows', () {
    test('counts every row and sums amounts; missing amount is 0', () {
      final totals = PosUploadOpenAgeTotals.fromRows([
        {'total_amount': 100.5},
        {'total_amount': 20},
        {'total_amount': null},
        <String, dynamic>{},
        'not a row',
      ]);
      expect(totals.count, 4);
      expect(totals.amount, 120.5);
    });

    test('no rows', () {
      final totals = PosUploadOpenAgeTotals.fromRows(const []);
      expect(totals.count, 0);
      expect(totals.amount, 0);
    });
  });
}
