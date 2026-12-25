import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/deal/crm_deal_controller.dart';

import '../support/crm_test_kit.dart';

void main() {
  setUp(setUpCrm);
  tearDown(Get.reset);

  testWidgets('Open asks for the stages that are neither Won nor Lost', (
    tester,
  ) async {
    final deals = Get.put(CrmDealController());
    await tester.pump();
    expect(crmApi.of('list', 'CRM Deal').single.filters, isEmpty);
    deals.toggleOpen();
    await tester.pump();
    expect(crmApi.of('list', 'CRM Deal').last.filters, {
      'status': ['in', ['Qualification', 'Negotiation']],
    });
    expect(deals.isOpenOnly, isTrue);
    deals.toggleStage('Won');
    await tester.pump();
    expect(deals.isOpenOnly, isFalse);
    expect(crmApi.of('list', 'CRM Deal').last.filters, {'status': 'Won'});
    deals.toggleOpen();
    deals.toggleOpen();
    await tester.pump();
    expect(crmApi.of('list', 'CRM Deal').last.filters, isEmpty);
  });

  testWidgets('search looks in the organisation, contact, number and email', (
    tester,
  ) async {
    final deals = Get.put(CrmDealController());
    await tester.pump();
    deals.onSearchChanged('acme');
    await tester.pump(const Duration(milliseconds: 510));
    final request = crmApi.of('list', 'CRM Deal').last;
    expect(request.orFilters!.keys, [
      'organization',
      'lead_name',
      'first_name',
      'last_name',
      'mobile_no',
      'email',
    ]);
    // Without these a deal with only a contact shows as its number.
    expect(request.fields, containsAll(['first_name', 'last_name']));
  });
}
