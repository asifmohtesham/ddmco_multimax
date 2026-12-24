import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/lead/crm_lead_controller.dart';

import '../support/crm_test_kit.dart';

Map<String, dynamic> _lead(String name, {String status = 'New'}) =>
    {'name': name, 'lead_name': name, 'status': status, 'converted': 0};

void main() {
  setUp(setUpCrm);
  tearDown(Get.reset);

  testWidgets('asks for open leads and leaves whose they are to the server', (
    tester,
  ) async {
    crmApi.docs['CRM Lead'] = [_lead('A')];
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    expect(crmApi.of('list', 'CRM Lead').single.filters, {'converted': 0});
    expect(leads.rows.single.name, 'A');
    expect(leads.isLoading.value, isFalse);
  });

  testWidgets('search looks in the name, organisation, number and email', (
    tester,
  ) async {
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    leads.onSearchChanged(' Ali ');
    await tester.pump(const Duration(milliseconds: 510));
    expect(crmApi.of('list', 'CRM Lead').last.orFilters, {
      for (final field in ['lead_name', 'organization', 'mobile_no', 'email'])
        field: ['like', '%Ali%'],
    });
  });

  testWidgets('a slow answer to an old search does not replace the new one', (
    tester,
  ) async {
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    final old = Completer<void>();
    crmApi.before = (r) async {
      if ('${r.orFilters}'.contains('old')) {
        await old.future;
        crmApi.docs['CRM Lead'] = [_lead('OLD')];
      } else if ('${r.orFilters}'.contains('new')) {
        crmApi.docs['CRM Lead'] = [_lead('NEW')];
      }
    };
    leads.onSearchChanged('old');
    await tester.pump(const Duration(milliseconds: 510));
    leads.onSearchChanged('new');
    await tester.pump(const Duration(milliseconds: 510));
    expect(leads.rows.single.name, 'NEW');
    old.complete();
    await tester.pump();
    expect(leads.rows.single.name, 'NEW');
  });

  testWidgets('loads the next page once and stops at the end', (tester) async {
    crmApi.docs['CRM Lead'] = [for (var i = 0; i < 25; i++) _lead('L$i')];
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    expect(leads.rows, hasLength(20));
    unawaited(leads.fetch(isLoadMore: true));
    unawaited(leads.fetch(isLoadMore: true));
    await tester.pump();
    expect(leads.rows, hasLength(25));
    expect(leads.hasMore.value, isFalse);
    expect(crmApi.of('list', 'CRM Lead').map((r) => r.start), [0, 20]);
  });

  testWidgets('stage chips follow the order set in Desk and toggle', (
    tester,
  ) async {
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    expect(leads.stages.map((s) => s.name), ['New', 'Contacted', 'Junk']);
    leads.toggleStage('Contacted');
    await tester.pump();
    expect(crmApi.of('list', 'CRM Lead').last.filters,
        {'converted': 0, 'status': 'Contacted'});
    leads.toggleStage('Contacted');
    await tester.pump();
    expect(crmApi.of('list', 'CRM Lead').last.filters, {'converted': 0});
  });

  for (final status in [403, 404]) {
    testWidgets('a lead that answers $status leaves the list', (tester) async {
      crmApi.docs['CRM Lead'] = [_lead('A'), _lead('B')];
      final leads = Get.put(CrmLeadController());
      await tester.pump();
      crmApi.before = (r) async {
        if (r.verb == 'get') throw crmError(status);
      };
      await leads.refreshRow('A');
      expect(leads.rows.map((l) => l.name), ['B']);
    });
  }

  testWidgets('coming back updates the row, and drops a converted lead', (
    tester,
  ) async {
    crmApi.docs['CRM Lead'] = [_lead('A'), _lead('B')];
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    crmApi.docs['CRM Lead']!.first['status'] = 'Contacted';
    await leads.refreshRow('A');
    expect(leads.rows.first.status, 'Contacted');
    crmApi.docs['CRM Lead']!.first['converted'] = 1;
    await leads.refreshRow('A');
    expect(leads.rows.map((l) => l.name), ['B']);
  });

  testWidgets('a failed load says so and can be retried', (tester) async {
    crmApi.before = (r) async {
      if (r.target == 'CRM Lead') throw crmError(500, message: 'Server busy');
    };
    final leads = Get.put(CrmLeadController());
    await tester.pump();
    expect(leads.loadError.value, 'Server busy');
    crmApi.before = null;
    await leads.fetch(clear: true);
    expect(leads.loadError.value, isNull);
  });
}
