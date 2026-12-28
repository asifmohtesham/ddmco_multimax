// The smaller findings of the review of 25 December 2026.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_call_outcome_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {'name': 'L1', 'first_name': 'Ali', 'status': 'New', 'modified': '1'},
    ];
    crmApi.docs['CRM Deal'] = [
      {'name': 'D1', 'organization': 'Acme', 'lead': 'L1', 'modified': '1'},
    ];
    crmApi.docs['CRM Task'] = [
      {
        'name': 1,
        'title': 'Call',
        'status': 'Todo',
        'description': '<p><b>Bold</b> text</p>',
        'modified': '1',
      },
    ];
  });
  tearDown(Get.reset);

  const lead = {'name': 'L1', 'mode': 'view'};
  const task = {'name': '1', 'mode': 'view'};

  group('a note a colleague changed meanwhile', () {
    const activities = 'crm.api.activities.get_activities';
    late CrmTimelineController timeline;

    List<Object> answer(String text, String modified) => [
      [],
      [],
      [
        {
          'name': 'N1',
          'title': 'Visit',
          'content': '<p>$text</p>',
          'modified': modified,
        },
      ],
      [],
      [],
    ];

    setUp(() async {
      crmApi.docs['FCRM Note'] = [
        {'name': 'N1'},
      ];
      crmApi.messages[activities] = answer('Old', 'first');
      timeline = CrmTimelineController(doctype: 'CRM Lead', name: 'L1');
      await timeline.load();
      crmApi.messages[activities] = answer('Theirs', 'second');
      crmApi.before = (r) async {
        if (r.verb == 'update' && r.data['modified'] != 'second') {
          throw crmError(
            417,
            exception: 'frappe.exceptions.TimestampMismatchError: x',
          );
        }
      };
    });

    Future<String?> save() =>
        timeline.saveNote(name: 'N1', title: 'Visit', text: 'Mine');

    test('is shown, and saving again replaces it', () async {
      final said = await save();
      expect(said, contains('Theirs'));
      expect(said, contains('Save again'));
      expect(await save(), isNull);
      expect(crmApi.of('update').last.data['content'], '<p>Mine</p>');
    });

    test('is not offered for replacing when it cannot be read', () async {
      final refuse = crmApi.before!;
      crmApi.before = (r) async {
        if (r.target == activities) throw crmError(null);
        await refuse(r);
      };
      expect(await save(), isNot(contains('Save again')));
    });
  });

  testWidgets('a new lead the server has already is not a version conflict', (
    tester,
  ) async {
    await openCrm(
      tester,
      AppRoutes.CRM_LEAD_FORM,
      arguments: const {'name': '', 'mode': 'new'},
    );
    final form = Get.find<CrmLeadFormController>()
      ..setValue('first_name', 'Ali');
    crmApi.before = (r) async {
      if (r.verb == 'create') throw crmError(409, message: 'Already exists');
    };
    await form.save();
    await tester.pump();
    expect(form.isStale.value, isFalse);
    expect(find.text('Already exists'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  group('a converted lead', () {
    setUp(() => crmApi.docs['CRM Lead']!.single['converted'] = 1);

    testWidgets('opens its deal', (tester) async {
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
      await tester.tap(find.text('Open deal'));
      await tester.pumpAndSettle();
      expect(crmApi.of('list', 'CRM Deal').first.filters, {'lead': 'L1'});
      expect(Get.currentRoute, AppRoutes.CRM_DEAL_FORM);
      expect(Get.find<CrmDealFormController>().name, 'D1');
    });

    testWidgets('says so when its deal is not visible', (tester) async {
      crmApi.docs['CRM Deal'] = [];
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
      await tester.tap(find.text('Open deal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('deal could not be found'), findsOneWidget);
      expect(Get.currentRoute, AppRoutes.CRM_LEAD_FORM);
      await tester.pumpAndSettle();
    });

    testWidgets('is the only one that offers it', (tester) async {
      crmApi.docs['CRM Lead']!.single['converted'] = 0;
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
      expect(find.text('Open deal'), findsNothing);
    });
  });

  for (final (way, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('a tap outside', (tester) => tester.tapAt(const Offset(200, 5))),
    ('Close', (tester) => tester.tap(find.byIcon(Icons.close))),
    (
      'a swipe',
      (tester) => tester.fling(
        find.textContaining('Why Junk'),
        const Offset(0, 500),
        2000,
      ),
    ),
  ]) {
    testWidgets('a note on a lost lead is not dropped by $way', (tester) async {
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
      await tester.tap(find.byTooltip('Change stage'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Junk'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Moved away');
      await leave(tester);
      await tester.pumpAndSettle();
      if (way != 'a swipe') {
        expect(find.text('Discard this note?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Moved away'), findsOneWidget);
    });
  }

  group('with the keyboard open, a sheet ends just above it:', () {
    const height = 844.0;
    const keyboard = 350.0;

    Future<void> openLead(WidgetTester tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, height);
      addTearDown(tester.view.reset);
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
    }

    Future<void> check(WidgetTester tester, String button) async {
      await tester.showKeyboard(find.byType(TextField).last);
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byType(TextField).last.hitTestable(),
        findsOneWidget,
        reason: 'the field being typed in',
      );
      await tester.ensureVisible(find.text(button));
      await tester.pumpAndSettle();
      final gap =
          height - keyboard - tester.getBottomLeft(find.text(button)).dy;
      expect(gap, inInclusiveRange(0, 90));
    }

    testWidgets('why a lead was lost', (tester) async {
      await openLead(tester);
      await tester.tap(find.byTooltip('Change stage'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Junk'));
      await tester.pumpAndSettle();
      await check(tester, 'Set to Junk');
    });

    testWidgets('a note', (tester) async {
      await openLead(tester);
      showCrmNoteSheet(CrmTimelineController(doctype: 'CRM Lead', name: 'L1'));
      await tester.pumpAndSettle();
      await check(tester, 'Save note');
    });

    testWidgets('a call outcome', (tester) async {
      await openLead(tester);
      showCrmCallOutcomeSheet(
        CrmContactOutcome(
          target: const ContactTarget(
            doctype: 'CRM Lead',
            name: 'L1',
            number: '+12025550143',
          ),
          isCall: true,
          startedAt: DateTime(2026, 12, 25, 9),
        ),
        CrmTimelineController(doctype: 'CRM Lead', name: 'L1'),
      );
      await tester.pumpAndSettle();
      await check(tester, "Don't log");
    });
  });

  group('the outcome of a call', () {
    Future<void> save(WidgetTester tester) async {
      await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead);
      showCrmCallOutcomeSheet(
        CrmContactOutcome(
          target: const ContactTarget(
            doctype: 'CRM Lead',
            name: 'L1',
            number: '+12025550143',
          ),
          isCall: true,
          startedAt: DateTime(2026, 12, 25, 9),
        ),
        CrmTimelineController(doctype: 'CRM Lead', name: 'L1'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Wants a quote');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    bool canChange(WidgetTester tester) => tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .every((chip) => chip.onSelected != null);

    for (final (what, failing, error) in [
      ('is fixed once logged', 'FCRM Note', crmError(500, message: 'Busy')),
      ('is fixed when it may be logged', 'CRM Call Log', crmError(null)),
    ]) {
      testWidgets(what, (tester) async {
        crmApi.before = (r) async {
          if (r.target == failing) throw error;
        };
        await save(tester);
        expect(canChange(tester), isFalse);
        expect(find.textContaining('can no longer change'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('can change after a refused log', (tester) async {
      crmApi.before = (r) async {
        if (r.target == 'CRM Call Log') throw crmError(403, message: 'No');
      };
      await save(tester);
      expect(canChange(tester), isTrue);
    });
  });

  testWidgets('a task warns before it drops formatting made in Desk', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: task);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    final warning = find.textContaining('replaces the formatting');
    expect(warning, findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Bold text'), 'New');
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'New'), 'Bold text');
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
  });

  testWidgets('plain task text needs no warning', (tester) async {
    crmApi.docs['CRM Task']!.single['description'] = '<p>Plain</p>';
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: task);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Plain'), 'New');
    await tester.pumpAndSettle();
    expect(find.textContaining('replaces the formatting'), findsNothing);
  });
}
