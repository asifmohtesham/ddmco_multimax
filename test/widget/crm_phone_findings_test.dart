// Found on a Pixel 7 against erp-testing on 25 December 2026.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/routes/app_routes.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {
        'name': 'L1',
        'first_name': 'Ali',
        'lead_name': 'Ali Khan',
        'organization': 'Acme Trading',
        'mobile_no': '+12025550143',
        'status': 'New',
        'converted': 0,
        'modified': '2026-12-25 10:00:00',
      },
    ];
    crmApi.docs['CRM Deal'] = [
      {
        'name': 'D1',
        'first_name': 'Solo',
        'status': 'Qualification',
        'expected_deal_value': 1500,
        'modified': '2026-12-25 10:00:00',
      },
    ];
    crmApi.docs['FCRM Note'] = <Map<String, dynamic>>[];
  });
  tearDown(Get.reset);

  const lead = {'name': 'L1', 'mode': 'view'};
  const activities = 'crm.api.activities.get_activities';

  testWidgets('the search page looks where the list looks', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD);
    await tester.tap(find.byTooltip('Search CRM Lead'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '555014');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('No CRM Lead found'), findsNothing);
    final hit = find.widgetWithText(ListTile, 'Ali Khan');
    expect(hit, findsOneWidget);
    expect(
      find.descendant(of: hit, matching: find.textContaining('Acme Trading')),
      findsOneWidget,
    );
    await tester.tap(hit);
    await tester.pumpAndSettle();
    expect(Get.currentRoute, AppRoutes.CRM_LEAD_FORM);
  });

  testWidgets('Edit on another tab goes to the fields', (tester) async {
    crmApi.messages[activities] = [[], [], [], [], []];
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
    await tester.tap(find.widgetWithText(Tab, 'Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Acme Trading'), findsOneWidget);
  });

  testWidgets('a note named after its first line shows it once', (
    tester,
  ) async {
    crmApi.messages[activities] = [
      [],
      [],
      [
        {
          'name': 'N1',
          'title': 'Price list',
          'content': '<p>Price list</p><p>Sent</p>',
        },
        {'name': 'N2', 'title': 'Visit', 'content': '<p>Liked it</p>'},
      ],
      [],
      [],
    ];
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
    await tester.tap(find.widgetWithText(Tab, 'Notes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Price list'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Visit'), findsOneWidget);
    expect(find.text('Liked it'), findsOneWidget);
  });

  testWidgets('a message with a button goes away by itself', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
    AppNotification.withAction('Task done', label: 'Undo', onPressed: () {});
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('the history starts sentences with a capital', (tester) async {
    crmApi.messages[activities] = [
      [
        {
          'activity_type': 'creation',
          'creation': '2026-12-25 10:00:00',
          'owner': kCrmMe,
          'data': 'created this lead',
        },
      ],
      [],
      [],
      [],
      [],
    ];
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
    await tester.tap(find.widgetWithText(Tab, 'Activity'));
    await tester.pumpAndSettle();
    expect(find.text('Created this lead'), findsOneWidget);
  });

  // The Pixel's screen, and its keyboard: it starts after the field has
  // scrolled and moves a little on most frames.
  for (final label in ['Next step', 'Deal value', 'Expected deal value']) {
    testWidgets('the keyboard does not hide $label', (tester) async {
      await openCrm(
        tester,
        AppRoutes.CRM_DEAL_FORM,
        arguments: {'name': 'D1', 'mode': 'view'},
        ownPadding: false,
      );
      tester.view
        ..devicePixelRatio = 2.625
        ..physicalSize = const Size(1080, 2400)
        ..padding = const FakeViewPadding(top: 136, bottom: 63);
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, label);
      const frame = Duration(milliseconds: 11);
      for (var scrolled = 0.0; scrolled <= 420; scrolled += 60) {
        await tester.dragFrom(const Offset(8, 500), const Offset(0, 2000));
        await tester.pumpAndSettle();
        await tester.timedDragFrom(
          const Offset(8, 860),
          Offset(0, -scrolled - 18),
          const Duration(seconds: 2),
        );
        await tester.pumpAndSettle();
        final y = field.evaluate().isEmpty ? 0.0 : tester.getCenter(field).dy;
        if (y < 200 || y > 850) continue;
        await tester.tapAt(Offset(200, y));
        await tester.pump();
        await tester.pump(frame * 12);
        for (var step = 1; step <= 24; step++) {
          final height = 953 * Curves.easeOut.transform(step / 24);
          tester.view
            ..viewInsets = FakeViewPadding(bottom: height.roundToDouble())
            ..padding = FakeViewPadding(
              top: 136,
              bottom: height > 63 ? 0 : 63 - height,
            );
          await tester.pump(frame);
          if (step.isEven) await tester.pump(frame);
        }
        await tester.pumpAndSettle();
        final box = tester.getRect(field);
        final where = '$label tapped at $y';
        expect(box.bottom, lessThanOrEqualTo(552), reason: where);
        expect(
          box.top,
          greaterThanOrEqualTo(tester.getRect(find.byType(TabBar)).bottom - 1),
          reason: where,
        );
        tester.view
          ..viewInsets = FakeViewPadding.zero
          ..padding = const FakeViewPadding(top: 136, bottom: 63);
        await tester.pumpAndSettle();
      }
    });
  }
}
