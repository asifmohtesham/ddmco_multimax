// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {
        'name': 'L1',
        'first_name': 'Ali',
        'last_name': 'Khan',
        'lead_name': 'Ali Khan',
        'organization': 'Acme Trading',
        'status': 'New',
        'mobile_no': '+971501234567',
        'email': 'ali.with.a.very.long.address@example-company.test',
        'lead_owner': 'sara@example.test',
        'modified': '2026-12-25 10:00:00',
      },
    ];
  });
  tearDown(Get.reset);

  const view = {'name': 'L1', 'mode': 'view'};

  testWidgets('shows the lead read-only until Edit is pressed', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: view);
    expect(find.text('Acme Trading'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Acme Trading'), findsOneWidget);
  });

  testWidgets('without write permission nothing can be changed', (
    tester,
  ) async {
    crmPermissions.denied.add('write');
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: view);
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.byTooltip('Change stage'), findsNothing);
    expect(find.byTooltip('Reassign'), findsNothing);
  });

  testWidgets('leaving with unsaved text asks first', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: view);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Acme Trading'), 'Acme LLC');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved Changes'), findsOneWidget);
    expect(find.text('Start page'), findsNothing);
    await tester.tap(find.text('Discard Changes'));
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('a new lead that was not filled in closes without asking', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: const {'name': '', 'mode': 'new'});
    expect(find.byTooltip('Change stage'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('the stage is changed from its sheet', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: view);
    await tester.tap(find.byTooltip('Change stage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contacted'));
    await tester.pumpAndSettle();
    expect(crmApi.of('update').single.data['status'], 'Contacted');
    expect(find.text('Contacted'), findsWidgets);
  });

  testWidgets('a lead is reassigned from the list of CRM users', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: view);
    await tester.tap(find.byTooltip('Reassign'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me Myself'));
    await tester.pumpAndSettle();
    expect(crmApi.of('update').single.data['lead_owner'], kCrmMe);
  });

  for (final brightness in Brightness.values) {
    for (final mode in ['view', 'new']) {
      testWidgets('fits large text, $mode, ${brightness.name}', (tester) async {
        await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
            arguments: {'name': mode == 'new' ? '' : 'L1', 'mode': mode},
            brightness: brightness,
            textScale: 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
