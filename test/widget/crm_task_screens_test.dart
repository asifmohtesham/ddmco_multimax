import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/task/crm_task_controller.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {'name': 'L1', 'first_name': 'Ali', 'status': 'New', 'modified': '1'},
    ];
    crmApi.docs['CRM Task'] = [
      {
        'name': 1,
        'title': 'Send the samples to the customer',
        'status': 'Todo',
        'priority': 'High',
        'due_date': '2026-01-05 10:30:00',
        'assigned_to': kCrmMe,
        'reference_doctype': 'CRM Lead',
        'reference_docname': 'L1',
        'modified': '1',
      },
      {
        'name': 2,
        'title': 'All day',
        'status': 'Todo',
        'all_day': 1,
        'due_date': '2026-01-06 00:00:00',
        'modified': '1',
      },
    ];
    crmApi.messages['crm.api.activities.get_activities'] = [
      [], [], [], crmApi.docs['CRM Task'], [],
    ];
  });
  tearDown(Get.reset);

  const task = {'name': '1', 'mode': 'view'};

  testWidgets('a due time is shown in full, an all-day one without a time', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_TASK);
    expect(find.text('Overdue (2)'), findsOneWidget);
    expect(find.text('5 Jan 2026, 10:30'), findsOneWidget);
    expect(find.text('6 Jan 2026'), findsOneWidget);
    expect(find.text('End of list'), findsOneWidget);
  });

  group('the customer a task is about', () {
    setUp(() {
      crmApi.docs['CRM Deal'] = [
        {'name': 'D1', 'organization': 'Acme Trading', 'modified': '1'},
      ];
      crmApi.docs['CRM Task']!.add({
        'name': 3,
        'title': 'Send the quote',
        'status': 'Todo',
        'reference_doctype': 'CRM Deal',
        'reference_docname': 'D1',
        'modified': '1',
      });
    });

    testWidgets('is named in the list, not given as a code', (tester) async {
      await openCrm(tester, AppRoutes.CRM_TASK);
      expect(find.text('High priority · Ali'), findsOneWidget);
      expect(find.text('Acme Trading'), findsOneWidget);
      expect(find.textContaining('L1'), findsNothing);
      expect(find.text('D1'), findsNothing);
      // One request for each kind of record, however many tasks there are.
      expect(crmApi.of('list', 'CRM Lead').single.filters, {
        'name': ['in', ['L1']],
      });
      expect(crmApi.of('list', 'CRM Deal').single.filters, {
        'name': ['in', ['D1']],
      });
    });

    testWidgets('is named on the task itself', (tester) async {
      await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: task);
      expect(find.text('Ali'), findsOneWidget);
      expect(find.text('L1'), findsNothing);
    });

    testWidgets('stays a code when the name cannot be read', (tester) async {
      crmApi.docs['CRM Lead'] = [];
      crmApi.before = (r) async {
        if (r.target == 'CRM Deal') throw crmError(403);
      };
      await openCrm(tester, AppRoutes.CRM_TASK);
      expect(find.text('High priority · L1'), findsOneWidget);
      expect(find.text('D1'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('still arrives when a refresh fails meanwhile', (tester) async {
      final answer = Completer<void>();
      crmApi.before = (r) async {
        if (r.target == 'CRM Lead') await answer.future;
      };
      await openCrm(tester, AppRoutes.CRM_TASK, settle: false);
      crmApi.before = (r) async => throw crmError(500);
      await Get.find<CrmTaskController>().load();
      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('High priority · Ali'), findsOneWidget);
    });

    testWidgets('does not hold back the tasks', (tester) async {
      final answer = Completer<void>();
      crmApi.before = (r) async {
        if (r.target == 'CRM Lead') await answer.future;
      };
      await openCrm(tester, AppRoutes.CRM_TASK, settle: false);
      expect(find.text('Send the samples to the customer'), findsOneWidget);
      expect(find.textContaining('L1'), findsNothing);
      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('High priority · Ali'), findsOneWidget);
    });
  });

  testWidgets('ticking offers to undo', (tester) async {
    await openCrm(tester, AppRoutes.CRM_TASK);
    await tester.tap(find.byTooltip('Mark as done').first);
    await tester.pumpAndSettle();
    expect(find.text('Send the samples to the customer'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Send the samples to the customer'), findsOneWidget);
  });

  testWidgets('no tasks and no answer read differently', (tester) async {
    crmApi.docs['CRM Task'] = [];
    await openCrm(tester, AppRoutes.CRM_TASK);
    expect(find.text('Nothing to follow up'), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    crmApi.before = (r) async {
      if (r.target == 'CRM Task') throw crmError(500, message: 'Busy');
    };
    await openCrm(tester, AppRoutes.CRM_TASK);
    expect(find.text('Busy'), findsOneWidget);
    crmApi.before = null;
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(find.text('Overdue (2)'), findsOneWidget);
  });

  testWidgets('a task opens its lead in its own place', (tester) async {
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: task);
    await tester.tap(find.text('Open lead'));
    await tester.pumpAndSettle();
    expect(Get.find<CrmLeadFormController>().name, 'L1');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('the tab of a lead lists its tasks and adds one to it', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: const {'name': 'L1', 'mode': 'view'});
    await tester.ensureVisible(find.widgetWithText(Tab, 'Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mark as done').first);
    await tester.pumpAndSettle();
    expect(crmApi.of('update', 'CRM Task').single.data, {'status': 'Done'});
    await tester.tap(find.text('All day'));
    await tester.pumpAndSettle();
    // The lead is one step back; opening it here would stack a second copy.
    expect(find.text('Open lead'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Call back');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(crmApi.of('create', 'CRM Task').single.data['reference_docname'],
        'L1');
  });

  for (final brightness in Brightness.values) {
    for (final (route, args) in [
      (AppRoutes.CRM_TASK, null),
      (AppRoutes.CRM_TASK_FORM, task),
      (AppRoutes.CRM_TASK_FORM, const {'name': '', 'mode': 'new'}),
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
