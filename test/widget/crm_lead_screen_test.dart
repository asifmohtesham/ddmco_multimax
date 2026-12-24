// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/lead/crm_lead_controller.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      for (var i = 0; i < 12; i++)
        {
          'name': 'CRM-LEAD-2026-000$i',
          'lead_name': 'Customer With A Rather Long Name $i',
          'organization': 'Organisation $i Trading Company LLC',
          'status': 'Contacted',
          'mobile_no': '+971 50 123 4567',
          'lead_owner': 'sara@example.test',
          'modified': '2026-12-25 10:00:00',
          'converted': 0,
        },
    ];
  });
  tearDown(Get.reset);

  testWidgets('shows who, which organisation, stage and owner', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD);
    expect(find.text('Customer With A Rather Long Name 0'), findsOneWidget);
    expect(find.text('Organisation 0 Trading Company LLC'), findsOneWidget);
    expect(find.text('Contacted'), findsWidgets);
    expect(find.text('Sara'), findsWidgets);
  });

  testWidgets('has a scrollbar, an end marker and clears the system bar', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD);
    final view = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar).first);
    expect(bar.controller, same(view.controller));
    view.controller!.jumpTo(view.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final end = find.text('End of list');
    expect(end, findsOneWidget);
    expect(tester.getBottomLeft(end).dy, lessThan(900 - 34));
  });

  testWidgets('says why it is empty', (tester) async {
    crmApi.docs['CRM Lead'] = [];
    await openCrm(tester, AppRoutes.CRM_LEAD);
    expect(find.text('No leads yet'), findsOneWidget);
    Get.find<CrmLeadController>().toggleStage('New');
    await tester.pumpAndSettle();
    expect(find.text('No matching leads'), findsOneWidget);
  });

  testWidgets('a failed load shows the reason and Reload', (tester) async {
    crmApi.before = (r) async {
      if (r.target == 'CRM Lead') throw crmError(500, message: 'Server busy');
    };
    await openCrm(tester, AppRoutes.CRM_LEAD);
    expect(find.text('Could not load leads'), findsOneWidget);
    expect(find.text('Server busy'), findsOneWidget);
    crmApi.before = null;
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load leads'), findsNothing);
  });

  testWidgets('New is offered only to those who may create', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    crmPermissions.denied.add('create');
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('fits large text in ${brightness.name} mode', (tester) async {
      await openCrm(tester, AppRoutes.CRM_LEAD,
          brightness: brightness, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
