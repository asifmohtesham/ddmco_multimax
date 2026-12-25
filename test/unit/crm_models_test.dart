import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/crm_activity.dart';
import 'package:multimax/app/data/models/crm_deal.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/models/crm_task.dart';

Map<String, dynamic> _entry(String type, String at, Map<String, dynamic> rest) =>
    {'activity_type': type, 'creation': at, 'owner': 'sara@example.test', ...rest};

void main() {
  group('CrmLead', () {
    test('reads the fields the app shows and treats nulls as blank', () {
      final lead = CrmLead.fromJson({
        'name': 'CRM-LEAD-2026-00001',
        'first_name': 'Ali',
        'lead_name': 'Ali Khan',
        'organization': null,
        'status': 'New',
        'mobile_no': '+971501234567',
        'converted': 1,
        'modified': '2026-12-25 10:00:00',
      });
      expect(lead.leadName, 'Ali Khan');
      expect(lead.organization, '');
      expect(lead.converted, isTrue);
    });

    test('titles a lead by organisation or number when it has no name', () {
      expect(CrmLead.fromJson({'name': 'L1', 'organization': 'Acme'}).title, 'Acme');
      expect(CrmLead.fromJson({'name': 'L1'}).title, 'L1');
    });
  });

  group('CrmDeal', () {
    test('reads values and contacts, the primary contact first', () {
      final deal = CrmDeal.fromJson({
        'name': 'CRM-DEAL-2026-00001',
        'organization': 'Acme',
        'status': 'Negotiation',
        'deal_value': '1500.5',
        'expected_deal_value': 2000,
        'expected_closure_date': '2027-01-10',
        'contacts': [
          {'contact': 'Second', 'full_name': 'Second', 'is_primary': 0},
          {'contact': 'Main', 'full_name': 'Main', 'mobile_no': '050', 'is_primary': 1},
        ],
      });
      expect(deal.dealValue, 1500.5);
      expect(deal.expectedDealValue, 2000);
      expect(deal.expectedClosureDate, '2027-01-10');
      expect(deal.contacts.map((c) => c.fullName), ['Main', 'Second']);
    });

    test('a list row carries no contacts', () {
      final deal = CrmDeal.fromJson({'name': 'D1', 'lead_name': 'Ali Khan'});
      expect(deal.contacts, isEmpty);
      expect(deal.title, 'Ali Khan');
    });

    test('titles a deal made from a contact name alone by that name', () {
      // Frappe CRM leaves lead_name empty on a deal that came from no lead.
      final deal = CrmDeal.fromJson({
        'name': 'CRM-DEAL-1',
        'lead_name': null,
        'first_name': 'Ali',
        'last_name': 'Khan',
      });
      expect(deal.title, 'Ali Khan');
    });

    test('phones the number on the deal, else the primary contact', () {
      final contacts = [
        {'full_name': 'Main', 'mobile_no': '0501234567', 'is_primary': 1},
      ];
      expect(
        CrmDeal.fromJson({'name': 'D', 'mobile_no': '044', 'contacts': contacts}).phoneNumber,
        '044',
      );
      expect(
        CrmDeal.fromJson({'name': 'D', 'contacts': contacts}).phoneNumber,
        '0501234567',
      );
    });
  });

  group('CrmTask', () {
    test('turns the numeric name into text', () {
      expect(CrmTask.fromJson({'name': 42, 'title': 'Call', 'status': 'Todo'}).name, '42');
    });

    test('is not all-day when the server does not know the field', () {
      expect(CrmTask.fromJson({'name': 1, 'title': 'x', 'status': 'Todo'}).allDay, isFalse);
    });

    test('Done and Canceled are closed', () {
      CrmTask at(String status) => CrmTask.fromJson({'name': 1, 'status': status});
      expect(at('Done').isClosed, isTrue);
      expect(at('Canceled').isClosed, isTrue);
      expect(at('In Progress').isClosed, isFalse);
    });
  });

  test('CrmStatus is lost or closed by its type, not by its name', () {
    final junk = CrmStatus.fromJson(
        {'name': 'Junk', 'type': 'Lost', 'color': 'purple', 'position': 6});
    final won = CrmStatus.fromJson({'name': 'Won', 'type': 'Won'});
    final open = CrmStatus.fromJson({'name': 'New', 'type': 'Open'});
    expect([junk.isLost, junk.isClosed], [true, true]);
    expect([won.isLost, won.isClosed], [false, true]);
    expect([open.isLost, open.isClosed], [false, false]);
  });

  group('CrmTimeline', () {
    test('reads activities, calls, notes and tasks, newest first', () {
      final timeline = CrmTimeline.fromMessage([
        [
          _entry('comment', '2026-12-25 09:00:00', {'content': '<p>Asked for a <b>price</b></p>'}),
          _entry('creation', '2026-12-24 08:00:00', {'data': 'created this lead'}),
        ],
        [
          {
            'name': 'call-1',
            'type': 'Outgoing',
            'status': 'No Answer',
            'to': '+971501234567',
            'caller': 'sara@example.test',
            'creation': '2026-12-25 08:00:00',
          },
        ],
        [
          {'name': 'n1', 'title': 'Visit', 'content': '<p>Liked samples</p>'},
        ],
        [
          {'name': 7, 'title': 'Send quote', 'status': 'Todo'},
        ],
        [],
      ]);
      expect(timeline.activities.map((a) => a.kind), ['comment', 'call', 'creation']);
      expect(timeline.activities.first.text, 'Asked for a price');
      expect(timeline.activities[1].text, 'Outgoing call to +971501234567: No Answer');
      expect(timeline.notes.single.plainText, 'Liked samples');
      expect(timeline.tasks.single.name, '7');
    });

    test('describes field changes and unfolds grouped ones', () {
      final timeline = CrmTimeline.fromMessage([
        [
          _entry('changed', '2026-12-25 09:02:00', {
            'data': {'field_label': 'Status', 'old_value': 'New', 'value': 'Contacted'},
            'other_versions': [
              _entry('added', '2026-12-25 09:01:00', {
                'data': {'field_label': 'Territory', 'value': 'Dubai'},
              }),
              _entry('removed', '2026-12-25 09:00:00', {
                'data': {'field_label': 'Website', 'value': 'x.test'},
              }),
            ],
          }),
        ],
        [], [], [], [],
      ]);
      expect(timeline.activities.map((a) => a.text), [
        'Status changed from New to Contacted',
        'Territory set to Dubai',
        'Website cleared',
      ]);
    });

    test('unfolds grouped notes', () {
      Map<String, dynamic> note(String title, String at) =>
          _entry('note', at, {'data': {'action': 'added', 'title': title}});
      final timeline = CrmTimeline.fromMessage([
        [
          {
            ...note('Second', '2026-12-25 10:00:00'),
            'other_notes': [note('First', '2026-12-25 09:00:00')],
          },
        ],
        [], [], [], [],
      ]);
      expect(timeline.activities.map((a) => a.text),
          ['Note added: Second', 'Note added: First']);
    });

    test('skips entry types it does not know', () {
      final timeline = CrmTimeline.fromMessage([
        [_entry('hologram', '2026-12-25 09:00:00', {'data': 'x'})],
        [], [], [], [],
      ]);
      expect(timeline.activities, isEmpty);
    });

    test('a reply that is not a list gives an empty timeline', () {
      for (final reply in [null, 'x', <String, dynamic>{}, <dynamic>[]]) {
        final timeline = CrmTimeline.fromMessage(reply);
        expect(timeline.activities, isEmpty);
        expect(timeline.notes, isEmpty);
        expect(timeline.tasks, isEmpty);
      }
    });
  });

  test('CrmNote shows formatted text as plain text', () {
    final note = CrmNote.fromJson(
        {'name': 'n', 'title': 'T', 'content': '<p>One</p><p>Two</p>'});
    expect(note.plainText, 'One\nTwo');
  });
}
