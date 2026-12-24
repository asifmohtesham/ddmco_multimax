// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

import '../support/crm_test_kit.dart';

const _activities = 'crm.api.activities.get_activities';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {
        'name': 'L1',
        'first_name': 'Ali',
        'organization': 'Acme Trading',
        'status': 'New',
        'modified': '1',
      },
    ];
    crmApi.docs['FCRM Note'] = [
      {
        'name': 'N1',
        'title': 'First visit',
        'content': '<p>Liked the samples</p>',
        'owner': 'sara@example.test',
        'modified': '2026-12-25 10:00:00',
      },
    ];
    crmApi.messages[_activities] = [
      [
        {
          'activity_type': 'changed',
          'creation': '2026-12-25 09:00:00',
          'owner': 'sara@example.test',
          'data': {'field_label': 'Status', 'old_value': 'New', 'value': 'Contacted'},
        },
      ],
      [],
      crmApi.docs['FCRM Note'],
      [],
      [],
    ];
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester, {
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) => openCrm(tester, AppRoutes.CRM_LEAD_FORM,
      arguments: const {'name': 'L1', 'mode': 'view'},
      brightness: brightness,
      textScale: textScale);

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.widgetWithText(Tab, label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, label));
    await tester.pumpAndSettle();
  }

  testWidgets('history is read when its tab opens, not with the form', (
    tester,
  ) async {
    await open(tester);
    expect(crmApi.of('call', _activities), isEmpty);
    await tab(tester, 'Activity');
    expect(find.text('Status changed from New to Contacted'), findsOneWidget);
    expect(find.textContaining('Sara'), findsOneWidget);
    await tab(tester, 'Notes');
    expect(find.text('First visit'), findsOneWidget);
    expect(crmApi.of('call', _activities), hasLength(1));
  });

  testWidgets('a new record has no tabs', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: const {'name': '', 'mode': 'new'});
    expect(find.byType(Tab), findsNothing);
  });

  testWidgets('a failed history offers Retry and leaves Details usable', (
    tester,
  ) async {
    crmApi.before = (r) async {
      if (r.target == _activities) throw crmError(500, message: 'Busy');
    };
    await open(tester);
    await tab(tester, 'Activity');
    expect(find.text('Busy'), findsOneWidget);
    await tab(tester, 'Details');
    expect(find.text('Acme Trading'), findsOneWidget);
    await tab(tester, 'Activity');
    crmApi.before = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Status changed from New to Contacted'), findsOneWidget);
  });

  testWidgets('a failed save keeps the sheet and its text', (tester) async {
    await open(tester);
    await tab(tester, 'Notes');
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Call on Sunday');
    crmApi.before = (r) async {
      if (r.verb == 'create') throw crmError(500, message: 'Busy');
    };
    await tester.tap(find.text('Save note'));
    await tester.pumpAndSettle();
    expect(find.text('Busy'), findsOneWidget);
    expect(find.text('Call on Sunday'), findsOneWidget);
    crmApi.before = null;
    await tester.tap(find.text('Save note'));
    await tester.pumpAndSettle();
    expect(find.text('Save note'), findsNothing);
    expect(crmApi.of('create').last.data['title'], 'Call on Sunday');
  });

  testWidgets('leaving a half-written note asks first', (tester) async {
    await open(tester);
    await tab(tester, 'Notes');
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Call on Sunday');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this note?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Call on Sunday'), findsOneWidget);
  });

  testWidgets('a note is deleted only after asking', (tester) async {
    await open(tester);
    await tab(tester, 'Notes');
    await tester.tap(find.byTooltip('Delete note'));
    await tester.pumpAndSettle();
    expect(crmApi.of('delete'), isEmpty);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(crmApi.of('delete').single.name, 'N1');
    expect(find.text('First visit'), findsNothing);
  });

  testWidgets('a history refused after reassigning does not hide the result', (
    tester,
  ) async {
    await open(tester);
    await tab(tester, 'Activity');
    crmApi.before = (r) async {
      if (r.verb == 'get') throw crmError(403);
      if (r.target == _activities) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        throw crmError(403, message: 'Not permitted');
      }
    };
    await Get.find<CrmLeadFormController>()
        .reassign('sara@example.test', 'Sara');
    await tester.pumpAndSettle();
    expect(find.text('Reassigned to Sara'), findsOneWidget);
    expect(find.text('Not permitted'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('fits large text, ${brightness.name}', (tester) async {
      await open(tester, brightness: brightness, textScale: 2);
      await tab(tester, 'Activity');
      await tab(tester, 'Notes');
      await tester.tap(find.text('First visit'));
      await tester.pumpAndSettle();
      expect(find.text('Save note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
