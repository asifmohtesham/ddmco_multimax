import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_open.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_controller.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Task'] = [
      {'name': 1, 'title': 'First', 'status': 'Todo', 'modified': '1'},
      {'name': 2, 'title': 'Second', 'status': 'Todo', 'modified': '1'},
    ];
    crmApi.docs['CRM Lead'] = [
      {'name': 'L1', 'first_name': 'Ali', 'status': 'New', 'modified': '1'},
      {'name': 'L2', 'first_name': 'Omar', 'status': 'New', 'modified': '1'},
    ];
  });
  tearDown(Get.reset);

  CrmTaskFormController task() => Get.find<CrmTaskFormController>();
  const first = {'name': '1', 'mode': 'view'};

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('a reminder replaces another task that is open', (tester) async {
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: first);
    openCrmRecord(AppRoutes.CRM_TASK_FORM, '2');
    await tester.pumpAndSettle();
    expect(task().record.value?.title, 'Second');
    expect(find.text('Second'), findsWidgets);
    await back(tester);
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('the task already open is read again', (tester) async {
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: first);
    crmApi.docs['CRM Task']!.first['title'] = 'Renamed';
    openCrmRecord(AppRoutes.CRM_TASK_FORM, '1');
    await tester.pumpAndSettle();
    expect(find.text('Renamed'), findsWidgets);
  });

  testWidgets('unsaved text is dropped only if the user agrees', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: first);
    task()
      ..edit()
      ..setValue('title', 'Typed');
    openCrmRecord(AppRoutes.CRM_TASK_FORM, '2');
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(task().value('title'), 'Typed');
    expect(task().record.value?.title, 'First');

    openCrmRecord(AppRoutes.CRM_TASK_FORM, '2');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard and open'));
    await tester.pumpAndSettle();
    expect(task().record.value?.title, 'Second');
  });

  testWidgets('a lead below another form is replaced as well', (tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: const {'name': 'L1', 'mode': 'view'});
    Get.toNamed(AppRoutes.CRM_TASK_FORM, arguments: first);
    await tester.pumpAndSettle();
    openCrmRecord(AppRoutes.CRM_LEAD_FORM, 'L2');
    await tester.pumpAndSettle();
    expect(Get.find<CrmLeadFormController>().record.value?.name, 'L2');
    await back(tester);
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('with no form open it goes on top of the page', (tester) async {
    await openCrm(tester, AppRoutes.CRM_TASK);
    openCrmRecord(AppRoutes.CRM_TASK_FORM, '2');
    await tester.pumpAndSettle();
    expect(task().record.value?.title, 'Second');
    await back(tester);
    expect(find.text('No date (2)'), findsOneWidget);
  });
}
