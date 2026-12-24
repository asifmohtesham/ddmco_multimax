// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_open.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Task'] = [
      {'name': 1, 'title': 'First', 'status': 'Todo', 'modified': '1'},
      {'name': 2, 'title': 'Second', 'status': 'Todo', 'modified': '1', 'reference_doctype': 'CRM Lead', 'reference_docname': 'L2'},
    ];
    crmApi.docs['CRM Deal'] = [
      {'name': 'D1', 'status': 'Qualification', 'modified': '1'},
      {'name': 'D2', 'status': 'Qualification', 'modified': '1'},
    ];
    crmApi.messages['crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal'] =
        'D2';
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

  String leadShown() => Get.find<CrmLeadFormController>().record.value!.name;
  const lead1 = {'name': 'L1', 'mode': 'view'};

  testWidgets('a lead below another form gives way, that form stays', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead1);
    Get.toNamed(AppRoutes.CRM_TASK_FORM, arguments: first);
    await tester.pumpAndSettle();
    task()
      ..edit()
      ..setValue('title', 'Typed');
    openCrmRecord(AppRoutes.CRM_LEAD_FORM, 'L2');
    await tester.pumpAndSettle();
    expect(leadShown(), 'L2');
    await back(tester);
    expect(task().value('title'), 'Typed');
  });

  testWidgets('Open lead shows the lead of the task, not one below it', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead1);
    openCrmRecord(AppRoutes.CRM_TASK_FORM, '2');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open lead'));
    await tester.pumpAndSettle();
    expect(leadShown(), 'L2');
    await back(tester);
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('Convert shows the new deal, not one below the lead', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_DEAL_FORM,
        arguments: const {'name': 'D1', 'mode': 'view'});
    openCrmRecord(AppRoutes.CRM_LEAD_FORM, 'L2');
    await tester.pumpAndSettle();
    Get.find<CrmLeadFormController>().convert();
    await tester.pumpAndSettle();
    expect(Get.find<CrmDealFormController>().record.value?.name, 'D2');
  });

  testWidgets('a task from the tab of a lead opened over another task', (
    tester,
  ) async {
    crmApi.messages['crm.api.activities.get_activities'] = [
      [], [], [], [crmApi.docs['CRM Task']!.last], [],
    ];
    await openCrm(tester, AppRoutes.CRM_TASK_FORM, arguments: first);
    openCrmRecord(AppRoutes.CRM_LEAD_FORM, 'L2');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(Tab, 'Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(task().record.value?.title, 'Second');
    await back(tester);
    expect(leadShown(), 'L2');
  });

  testWidgets('a note being written is not covered without asking', (
    tester,
  ) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM, arguments: lead1);
    showCrmNoteSheet(Get.find<CrmLeadFormController>().timeline);
    await tester.pumpAndSettle();
    openCrmRecord(AppRoutes.CRM_LEAD_FORM, 'L2');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard and open'));
    await tester.pumpAndSettle();
    expect(leadShown(), 'L2');
    await back(tester);
    expect(find.text('Start page'), findsOneWidget);
    expect(find.text('New note'), findsNothing);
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
