import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/core/utils/html_text.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';

const _lost = CrmStatus(name: 'Junk', type: 'Lost');
const _open = CrmStatus(name: 'Contacted', type: 'Ongoing');

CrmTask _due(DateTime? at, {bool allDay = false}) =>
    CrmTask(name: '1', title: 'x', status: 'Todo', dueDate: at, allDay: allDay);

void main() {
  final now = DateTime(2026, 12, 25, 10);

  test('a new lead belongs to its creator and leaves blanks out', () {
    expect(newLeadPayload(owner: 'a@x', values: {'first_name': 'Ali', 'email': ''}),
        {'lead_owner': 'a@x', 'first_name': 'Ali'});
  });

  group('stages', () {
    test('a Lost stage needs a reason, and "Other" needs a note', () {
      expect(stageError(_lost), 'Choose a reason');
      expect(stageError(_lost, lostReason: 'Other'), 'Add a note for "Other"');
      expect(stageError(_lost, lostReason: 'Other', lostNotes: '  '), 'Add a note for "Other"');
      expect(stageError(_lost, lostReason: 'Other', lostNotes: 'Moved away'), isNull);
      expect(stageError(_lost, lostReason: 'Pricing'), isNull);
    });

    test('other stages need nothing', () => expect(stageError(_open), isNull));

    test('the reason is sent only with a Lost stage', () {
      expect(stagePayload(_lost, lostReason: 'Pricing', lostNotes: ' Too dear ', modified: 'm'),
          {'status': 'Junk', 'lost_reason': 'Pricing', 'lost_notes': 'Too dear', 'modified': 'm'});
      expect(stagePayload(_open, lostReason: 'Pricing'), {'status': 'Contacted'});
    });
  });

  group('bucketOf', () {
    test('a time already passed today is overdue', () {
      expect(bucketOf(_due(DateTime(2026, 12, 25, 9)), now), TaskBucket.overdue);
    });
    test('an all-day task is not overdue on its day', () {
      expect(bucketOf(_due(DateTime(2026, 12, 25), allDay: true), now), TaskBucket.today);
      expect(bucketOf(_due(DateTime(2026, 12, 24), allDay: true), now), TaskBucket.overdue);
    });
    test('later today, another day and no date', () {
      expect(bucketOf(_due(DateTime(2026, 12, 25, 18)), now), TaskBucket.today);
      expect(bucketOf(_due(DateTime(2026, 12, 26)), now), TaskBucket.upcoming);
      expect(bucketOf(_due(null), now), TaskBucket.noDate);
    });
  });

  test('whatsappNumber writes numbers the way wa.me expects', () {
    expect(whatsappNumber('+971 50 123 4567'), '971501234567');
    expect(whatsappNumber('050 123 4567'), '971501234567');
    expect(whatsappNumber('00966 50 123 4567'), '966501234567');
    // Excel drops the leading zero of a mobile number.
    expect(whatsappNumber('501234567'), '971501234567');
    expect(whatsappNumber('04 123 4567'), '97141234567');
    expect(whatsappNumber('0123456789012'), isNull);
    expect(whatsappNumber('123'), isNull);
    expect(whatsappNumber(''), isNull);
  });

  test('plainTextToHtml escapes text and keeps its lines', () {
    expect(plainTextToHtml('a < b\nc'), '<p>a &lt; b</p><p>c</p>');
    expect(htmlToPlainText(plainTextToHtml('R&D <ok>\n\nend')), 'R&D <ok>\n\nend');
  });
}
