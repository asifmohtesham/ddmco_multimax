import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

import '../support/crm_test_kit.dart';

const _convert = 'crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal';
const _create = 'crm.fcrm.doctype.crm_deal.crm_deal.create_deal';

void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {'name': 'L1', 'first_name': 'Ali', 'status': 'New', 'modified': '1'},
    ];
    crmApi.docs['CRM Deal'] = [
      {
        'name': 'D1',
        'organization': 'Acme',
        'status': 'Negotiation',
        'deal_value': 1500.0,
        'probability': 40,
        'deal_owner': kCrmMe,
        'modified': 'first',
      },
    ];
    crmApi.messages[_convert] = 'D1';
    crmApi.messages[_create] = 'D1';
  });
  tearDown(Get.reset);

  Future<CrmLeadFormController> openLead(WidgetTester tester) async {
    await openCrm(tester, AppRoutes.CRM_LEAD_FORM,
        arguments: const {'name': 'L1', 'mode': 'view'});
    return Get.find<CrmLeadFormController>();
  }

  Future<CrmDealFormController> openDeal(
    WidgetTester tester, {
    String mode = 'view',
  }) async {
    await openCrm(tester, AppRoutes.CRM_DEAL_FORM,
        arguments: {'name': mode == 'new' ? '' : 'D1', 'mode': mode});
    return Get.find<CrmDealFormController>();
  }

  testWidgets('converting twice in a row sends one request', (tester) async {
    final lead = await openLead(tester);
    final gate = Completer<void>();
    crmApi.before =
        (r) => r.target == _convert ? gate.future : Future.value();
    final first = lead.convert();
    await lead.convert();
    gate.complete();
    await first;
    await tester.pumpAndSettle();
    expect(crmApi.of('call', _convert), hasLength(1));
    expect(Get.currentRoute, AppRoutes.CRM_DEAL_FORM);
    expect(Get.find<CrmDealFormController>().name, 'D1');
  });

  testWidgets('after a timeout, trying again opens the deal that exists', (
    tester,
  ) async {
    final lead = await openLead(tester);
    crmApi.before = (r) async {
      if (r.target == _convert) throw crmError(null);
    };
    await lead.convert();
    await tester.pumpAndSettle();
    expect(find.textContaining('No answer from the server'), findsOneWidget);
    expect(Get.currentRoute, AppRoutes.CRM_LEAD_FORM);
    crmApi.before = null;
    await lead.convert();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, AppRoutes.CRM_DEAL_FORM);
    expect(crmApi.of('call', _convert).last.data,
        {'lead': 'L1', 'if_converted': 'Return Existing'});
  });

  testWidgets('a new deal belongs to the person who creates it', (
    tester,
  ) async {
    final deal = await openDeal(tester, mode: 'new');
    deal
      ..setValue('organization_name', 'New Co')
      ..setValue('first_name', 'Omar')
      ..setValue('mobile_no', '0501234567')
      ..setValue('expected_deal_value', '2,500');
    await deal.save();
    await tester.pumpAndSettle();
    expect(crmApi.of('call', _create).single.data['doc'], {
      'deal_owner': kCrmMe,
      'organization_name': 'New Co',
      'first_name': 'Omar',
      'mobile_no': '0501234567',
      'expected_deal_value': 2500.0,
    });
    expect(deal.record.value!.name, 'D1');
    expect(deal.isDirty.value, isFalse);
  });

  testWidgets('a new deal needs an organisation or a contact', (tester) async {
    final deal = await openDeal(tester, mode: 'new');
    deal.setValue('email', 'a@example.test');
    await deal.save();
    await tester.pumpAndSettle();
    expect(crmApi.of('call', _create), isEmpty);
    expect(find.text('Enter an organisation or a contact name'),
        findsOneWidget);
  });

  testWidgets('the server\'s reason is shown as it is, and the text stays', (
    tester,
  ) async {
    final deal = await openDeal(tester);
    deal
      ..edit()
      ..setValue('next_step', 'Send samples');
    crmApi.before = (r) async {
      if (r.verb == 'update') {
        throw crmError(417, message: 'Expected deal value is required.');
      }
    };
    await deal.save();
    await tester.pumpAndSettle();
    expect(find.text('Expected deal value is required.'), findsOneWidget);
    expect(deal.value('next_step'), 'Send samples');
    expect(deal.isDirty.value, isTrue);
  });

  testWidgets('numbers are sent as numbers and must be numbers', (
    tester,
  ) async {
    final deal = await openDeal(tester);
    expect(deal.value('deal_value'), '1500');
    deal
      ..edit()
      ..setValue('deal_value', 'lots');
    await deal.save();
    await tester.pumpAndSettle();
    expect(find.text('Deal value must be a number'), findsOneWidget);
    expect(crmApi.of('update'), isEmpty);
    deal.setValue('deal_value', '1750.5');
    await deal.save();
    await tester.pumpAndSettle();
    expect(crmApi.of('update').single.data,
        {'deal_value': 1750.5, 'modified': 'first'});
  });
}
