import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/task/crm_task_controller.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_controller.dart';

import '../support/crm_test_kit.dart';

String _at(Duration fromNow) =>
    DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now().add(fromNow));

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Task'] = [
      {'name': 1, 'title': 'No date', 'status': 'Backlog', 'modified': '1'},
      {
        'name': 2,
        'title': 'Later',
        'status': 'Todo',
        'due_date': _at(const Duration(days: 3)),
      },
      {
        'name': 3,
        'title': 'Late',
        'status': 'In Progress',
        'due_date': _at(const Duration(days: -2)),
      },
      {
        'name': 4,
        'title': 'All day today',
        'status': 'Todo',
        'all_day': 1,
        'due_date': '${DateFormat('yyyy-MM-dd').format(DateTime.now())} 00:00:00',
      },
    ];
  });
  tearDown(Get.reset);

  group('list', () {
    testWidgets('asks for my open tasks and groups them by due time', (
      tester,
    ) async {
      final tasks = Get.put(CrmTaskController());
      await tester.pump();
      expect(crmApi.of('list', 'CRM Task').single.filters, {
        'assigned_to': kCrmMe,
        'status': ['not in', ['Done', 'Canceled']],
      });
      expect(tasks.buckets.map((b) => b.$1), [
        TaskBucket.overdue,
        TaskBucket.today,
        TaskBucket.upcoming,
        TaskBucket.noDate,
      ]);
      expect(tasks.buckets.map((b) => b.$2.single.title),
          ['Late', 'All day today', 'Later', 'No date']);
    });

    testWidgets('a ticked task leaves the list; a refused tick brings it back', (
      tester,
    ) async {
      final tasks = Get.put(CrmTaskController());
      await tester.pump();
      final late = tasks.rows.firstWhere((t) => t.title == 'Late');
      await tasks.setDone(late, true);
      expect(crmApi.of('update').single.data, {'status': 'Done'});
      expect(tasks.rows.map((t) => t.title), isNot(contains('Late')));
      await tasks.setDone(late, false);
      expect(crmApi.of('update').last.data, {'status': 'In Progress'});
      expect(tasks.rows.map((t) => t.title), contains('Late'));

      crmApi.before = (r) async {
        if (r.verb == 'update') throw crmError(403);
      };
      await tasks.setDone(late, true);
      expect(tasks.rows.map((t) => t.title), contains('Late'));
    });
  });

  group('form', () {
    Future<CrmTaskFormController> open(
      WidgetTester tester,
      Map<String, dynamic> arguments,
    ) async {
      await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: arguments);
      return Get.find<CrmTaskFormController>();
    }

    const fresh = {
      'name': '',
      'mode': 'new',
      'reference_doctype': 'CRM Lead',
      'reference_docname': 'L1',
    };

    testWidgets('a new task is mine and belongs to the record it came from', (
      tester,
    ) async {
      final form = await open(tester, fresh);
      expect(form.isDirty.value, isFalse);
      form
        ..setValue('title', 'Send samples')
        ..setValue('due_day', '2027-01-05')
        ..setValue('due_time', '10:30');
      await form.save();
      await tester.pumpAndSettle();
      expect(crmApi.of('create', 'CRM Task').single.data, {
        'title': 'Send samples',
        'status': 'Todo',
        'priority': 'Medium',
        'assigned_to': kCrmMe,
        'reference_doctype': 'CRM Lead',
        'reference_docname': 'L1',
        'due_date': '2027-01-05 10:30:00',
      });
      expect(form.isDirty.value, isFalse);
    });

    testWidgets('a date without a time is refused', (tester) async {
      final form = await open(tester, fresh);
      form
        ..setValue('title', 'Send samples')
        ..setValue('due_day', '2027-01-05');
      await form.save();
      await tester.pumpAndSettle();
      expect(find.text('Choose a time to get a reminder'), findsOneWidget);
      expect(crmApi.of('create'), isEmpty);
    });

    testWidgets('an all-day task keeps its day until a time is chosen', (
      tester,
    ) async {
      final form = await open(tester, {'name': '4', 'mode': 'view'});
      form
        ..edit()
        ..setValue('title', 'Visit');
      await form.save();
      await tester.pumpAndSettle();
      expect(crmApi.of('update').single.data.containsKey('due_date'), isFalse);
      form
        ..edit()
        ..setValue('due_day', '2027-01-05')
        ..setValue('due_time', '09:00');
      await form.save();
      await tester.pumpAndSettle();
      expect(crmApi.of('update').last.data['due_date'], '2027-01-05 09:00:00');
      expect(crmApi.of('update').last.data['all_day'], 0);
    });

    testWidgets('a cleared date is sent as none', (tester) async {
      final form = await open(tester, {'name': '2', 'mode': 'view'});
      form
        ..edit()
        ..clearDue();
      await form.save();
      await tester.pumpAndSettle();
      final sent = crmApi.of('update').single.data;
      expect(sent.containsKey('due_date'), isTrue);
      expect(sent['due_date'], isNull);
    });

    testWidgets('an untouched description is not sent', (tester) async {
      crmApi.docs['CRM Task']!.first['description'] = '<p><b>Bold</b> text</p>';
      final form = await open(tester, {'name': '1', 'mode': 'view'});
      expect(form.value('description'), 'Bold text');
      form
        ..edit()
        ..setValue('priority', 'High');
      await form.save();
      await tester.pumpAndSettle();
      expect(crmApi.of('update').single.data,
          {'priority': 'High', 'modified': '1'});
    });

    testWidgets('a deleted task says so', (tester) async {
      await open(tester, {'name': '99', 'mode': 'view'});
      expect(find.text('This task no longer exists'), findsOneWidget);
    });
  });
}
