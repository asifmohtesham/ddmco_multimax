// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_call_outcome_sheet.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {'name': 'L1', 'first_name': 'Ali', 'status': 'New', 'mobile_no': '050 123 4567', 'modified': '1'},
      {'name': 'L2', 'first_name': 'Omar', 'status': 'New', 'modified': '1'},
      {'name': 'L3', 'first_name': 'Zed', 'status': 'New', 'mobile_no': '1234', 'modified': '1'},
    ];
  });
  tearDown(Get.reset);

  Future<void> openSheet(
    WidgetTester tester, {
    bool isCall = true,
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: const {'name': 'L1', 'mode': 'view'},
        brightness: brightness,
        textScale: textScale);
    showCrmCallOutcomeSheet(
      CrmContactOutcome(
        target: const ContactTarget(
            doctype: 'CRM Lead', name: 'L1', number: '050 123 4567'),
        isCall: isCall,
        startedAt: DateTime(2026, 12, 25, 9),
      ),
      CrmTimelineController(doctype: 'CRM Lead', name: 'L1'),
    );
    await tester.pumpAndSettle();
  }

  VoidCallback? pressed(WidgetTester tester, String label) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .onPressed;

  for (final (lead, call, chat) in const [
    ('L1', true, true),
    ('L2', false, false),
    ('L3', true, false),
  ]) {
    testWidgets('Call and WhatsApp follow the number of $lead', (tester) async {
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
          arguments: {'name': lead, 'mode': 'view'});
      // Without a number the button offers to add one.
      expect(find.text('Add number'), call ? findsNothing : findsOneWidget);
      if (call) expect(pressed(tester, 'Call'), isNotNull);
      final whatsapp = tester.widget<InkWell>(
        find.ancestor(
          of: find.text('WhatsApp'),
          matching: find.byType(InkWell),
        ),
      );
      expect(whatsapp.onTap != null, chat);
    });
  }

  testWidgets('a call is saved with its outcome', (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('No answer'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(crmApi.of('create', 'CRM Call Log').single.data['status'],
        'No Answer');
    expect(find.text('How did the call go?'), findsNothing);
  });

  testWidgets('closing saves nothing', (tester) async {
    await openSheet(tester);
    await tester.tap(find.text("Don't log"));
    await tester.pumpAndSettle();
    expect(find.text('How did the call go?'), findsNothing);
    expect(crmApi.of('create'), isEmpty);
  });

  testWidgets('typed text is not dropped without asking', (tester) async {
    await openSheet(tester);
    await tester.enterText(find.byType(TextField), 'Wants a quote');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this note?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('How did the call go?'), findsNothing);
    expect(crmApi.of('create'), isEmpty);
  });

  testWidgets('a refused save keeps the text and says why', (tester) async {
    crmApi.before = (r) async {
      if (r.verb == 'create') throw crmError(403, message: 'Not permitted');
    };
    await openSheet(tester);
    await tester.enterText(find.byType(TextField), 'Wants a quote');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Not permitted'), findsOneWidget);
    expect(find.text('Wants a quote'), findsOneWidget);
  });

  testWidgets('WhatsApp asks for a note, not an outcome', (tester) async {
    await openSheet(tester, isCall: false);
    expect(find.text('No answer'), findsNothing);
    expect(find.text('Add a note about the chat?'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('fits large text and an unknown number, ${brightness.name}', (
      tester,
    ) async {
      final auth = Get.find<AuthenticationController>();
      auth.currentUser.value = auth.currentUser.value!.copyWith(mobileNo: '');
      await openSheet(tester, brightness: brightness, textScale: 2);
      expect(find.text('Your phone number'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
