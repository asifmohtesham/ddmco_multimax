import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

import '../support/crm_test_kit.dart';

const _junk = CrmStatus(name: 'Junk', type: 'Lost');
const _contacted = CrmStatus(name: 'Contacted', type: 'Ongoing');

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {
        'name': 'L1',
        'first_name': 'Ali',
        'lead_name': 'Ali Khan',
        'organization': 'Acme',
        'status': 'New',
        'email': 'ali@example.test',
        'lead_owner': kCrmMe,
        'converted': 0,
        'modified': 'first',
      },
    ];
  });
  tearDown(Get.reset);

  Future<CrmLeadFormController> open(
    WidgetTester tester, {
    String name = 'L1',
    String mode = 'view',
  }) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: {'name': name, 'mode': mode});
    return Get.find<CrmLeadFormController>();
  }

  testWidgets('a new lead is owned by the person who creates it', (
    tester,
  ) async {
    final form = await open(tester, name: '', mode: 'new');
    form.setValue('first_name', 'Omar');
    form.setValue('mobile_no', '0501234567');
    await form.save();
    await tester.pumpAndSettle();
    expect(crmApi.of('create', 'CRM Lead').single.data, {
      'lead_owner': kCrmMe,
      'first_name': 'Omar',
      'mobile_no': '0501234567',
    });
    expect(form.name, 'CRM Lead-NEW');
    expect(form.mode.value, 'view');
  });

  testWidgets('a lead without a first name is not sent', (tester) async {
    final form = await open(tester, name: '', mode: 'new');
    form.setValue('organization', 'Acme');
    await form.save();
    await tester.pumpAndSettle();
    expect(crmApi.of('create'), isEmpty);
    expect(find.text('First name is required'), findsOneWidget);
  });

  testWidgets('an update sends only what changed and the version it read', (
    tester,
  ) async {
    final form = await open(tester);
    form.edit();
    form.setValue('organization', 'Acme Trading');
    expect(form.isDirty.value, isTrue);
    form.setValue('organization', 'Acme');
    expect(form.isDirty.value, isFalse);
    form.setValue('job_title', 'Buyer');
    await form.save();
    await tester.pumpAndSettle();
    expect(crmApi.of('update').single.data,
        {'job_title': 'Buyer', 'modified': 'first'});
    expect(form.isDirty.value, isFalse);
    expect(form.mode.value, 'view');
  });

  testWidgets('a refused save shows the reason and keeps the typed text', (
    tester,
  ) async {
    final form = await open(tester);
    form
      ..edit()
      ..setValue('email', 'nonsense');
    crmApi.before = (r) async {
      if (r.verb == 'update') throw crmError(417, message: 'Invalid email');
    };
    await form.save();
    await tester.pumpAndSettle();
    expect(find.text('Invalid email'), findsOneWidget);
    expect(form.value('email'), 'nonsense');
    expect(form.isDirty.value, isTrue);
    expect(form.isSaving.value, isFalse);
  });

  testWidgets('a colleague\'s change is loaded without losing typed text', (
    tester,
  ) async {
    final form = await open(tester);
    form
      ..edit()
      ..setValue('job_title', 'Buyer');
    crmApi.docs['CRM Lead']!.single.addAll(
        {'organization': 'Acme LLC', 'modified': 'second'});
    crmApi.before = (r) async {
      if (r.verb == 'update' && r.data['modified'] == 'first') {
        throw crmError(409, exception: 'TimestampMismatchError');
      }
    };
    await form.save();
    await tester.pumpAndSettle();
    expect(form.value('job_title'), 'Buyer');
    await form.reloadDocument();
    await tester.pumpAndSettle();
    expect(form.value('organization'), 'Acme LLC');
    expect(form.value('job_title'), 'Buyer');
    expect(form.isDirty.value, isTrue);
  });

  testWidgets('saving twice sends one request', (tester) async {
    final form = await open(tester);
    form
      ..edit()
      ..setValue('job_title', 'Buyer');
    final gate = Completer<void>();
    crmApi.before = (r) => r.verb == 'update' ? gate.future : Future.value();
    final first = form.save();
    await form.save();
    gate.complete();
    await first;
    await tester.pumpAndSettle();
    expect(crmApi.of('update'), hasLength(1));
  });

  testWidgets('a Lost stage is not sent without its reason', (tester) async {
    final form = await open(tester);
    expect(await form.changeStage(_junk), isFalse);
    expect(crmApi.of('update'), isEmpty);
    expect(await form.changeStage(_junk, lostReason: 'Pricing'), isTrue);
    await tester.pumpAndSettle();
    expect(crmApi.of('update').single.data,
        {'status': 'Junk', 'lost_reason': 'Pricing', 'modified': 'first'});
    expect(form.record.value!.status, 'Junk');
  });

  testWidgets('changing the stage keeps unsaved text', (tester) async {
    final form = await open(tester);
    form
      ..edit()
      ..setValue('job_title', 'Buyer');
    await form.changeStage(_contacted);
    await tester.pumpAndSettle();
    expect(form.record.value!.status, 'Contacted');
    expect(form.value('job_title'), 'Buyer');
    expect(form.isDirty.value, isTrue);
  });

  testWidgets('giving a lead away closes the form when access is lost', (
    tester,
  ) async {
    final form = await open(tester);
    crmApi.before = (r) async {
      if (r.verb == 'get' && crmApi.of('update').isNotEmpty) {
        throw crmError(403);
      }
    };
    await form.reassign('sara@example.test', 'Sara');
    await tester.pumpAndSettle();
    expect(crmApi.of('update').single.data,
        {'lead_owner': 'sara@example.test', 'modified': 'first'});
    expect(find.text('Start page'), findsOneWidget);
    expect(find.text('Reassigned to Sara'), findsOneWidget);
  });

  testWidgets('a manager who still has access stays on the lead', (
    tester,
  ) async {
    final form = await open(tester);
    await form.reassign('sara@example.test', 'Sara');
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsNothing);
    expect(form.record.value!.leadOwner, 'sara@example.test');
  });

  testWidgets('a lead that cannot be read says so', (tester) async {
    await open(tester, name: 'GONE');
    expect(find.text('This lead no longer exists'), findsOneWidget);
  });
}
