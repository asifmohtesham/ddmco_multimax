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
      {'name': 'L1', 'first_name': 'Ali', 'status': 'New', 'modified': '1'},
    ];
    crmApi.docs['CRM Deal'] = [
      {
        'name': 'D1',
        'organization': 'Acme Trading',
        'status': 'Negotiation',
        'deal_value': 15000.0,
        'currency': 'AED',
        'expected_closure_date': '2027-01-15',
        'deal_owner': 'sara@example.test',
        'modified': '2026-12-25 10:00:00',
        'contacts': [
          {'contact': 'C2', 'full_name': 'Second Person'},
          {'contact': 'C1', 'full_name': 'Main Person', 'is_primary': 1},
        ],
      },
    ];
  });
  tearDown(Get.reset);

  const lead = {'name': 'L1', 'mode': 'view'};
  const deal = {'name': 'D1', 'mode': 'view'};

  testWidgets('the list shows value, closing date and owner', (tester) async {
    await openCrm(tester, AppRoutes.CRM_DEAL);
    expect(find.text('Acme Trading'), findsOneWidget);
    expect(find.text('AED 15,000'), findsOneWidget);
    expect(find.text('15 Jan 2027'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Open'), findsWidgets);
  });

  testWidgets('the form lists contacts, the main one first', (tester) async {
    await openCrm(tester, AppRoutes.CRM_DEAL_FORM, arguments: deal);
    await tester.scrollUntilVisible(find.text('Second Person'), 100,
        scrollable: find.byType(Scrollable).first);
    expect(
      tester.getTopLeft(find.text('Main Person')).dy,
      lessThan(tester.getTopLeft(find.text('Second Person')).dy),
    );
  });

  testWidgets('Convert explains what happens before it does it', (
    tester,
  ) async {
    crmApi.messages['crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal'] =
        'D1';
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
    await tester.scrollUntilVisible(find.text('Convert to deal'), 100,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Convert to deal'));
    await tester.pumpAndSettle();
    expect(
      find.text('If this email or number already belongs to a contact, '
          'that contact is used.'),
      findsOneWidget,
    );
    expect(crmApi.of('call').where((r) => r.target.contains('convert')),
        isEmpty);
    await tester.tap(find.text('Convert'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, AppRoutes.CRM_DEAL_FORM);
  });

  for (final (label, change) in [
    ('converted', {'converted': 1}),
    ('lost', {'status': 'Junk'}),
  ]) {
    testWidgets('a $label lead cannot be converted', (tester) async {
      crmApi.docs['CRM Lead']!.single.addAll(change);
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
      expect(find.text('Ali'), findsWidgets);
      expect(find.text('Convert to deal'), findsNothing);
    });
  }

  for (final brightness in Brightness.values) {
    for (final (route, args) in [
      (AppRoutes.CRM_DEAL, null),
      (AppRoutes.CRM_DEAL_FORM, deal),
      (AppRoutes.CRM_DEAL_FORM, const {'name': '', 'mode': 'new'}),
    ]) {
      testWidgets('fits large text, $route $args, ${brightness.name}', (
        tester,
      ) async {
        await openCrm(tester, route,
            arguments: args, brightness: brightness, textScale: 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
