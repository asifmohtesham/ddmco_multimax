// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';

import '../support/crm_test_kit.dart';

const _lead = ContactTarget(
  doctype: 'CRM Lead',
  name: 'L1',
  number: '050 123 4567',
);

void _leaveAndReturn(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  late List<Uri> opened;
  late List<CrmContactOutcome> returned;
  late CrmContactLauncher launcher;
  var answer = true;

  setUp(() {
    setUpCrm();
    opened = [];
    returned = [];
    answer = true;
    launcher = CrmContactLauncher(
      launch: (uri) async {
        opened.add(uri);
        return answer;
      },
      onReturn: returned.add,
    );
  });
  tearDown(() {
    launcher.dispose();
    Get.reset();
  });

  testWidgets('Call opens the phone and asks once on return', (tester) async {
    await launcher.call(_lead);
    expect(opened.single.toString(), 'tel:0501234567');
    expect(returned, isEmpty);
    _leaveAndReturn(tester);
    _leaveAndReturn(tester);
    expect(returned.single.isCall, isTrue);
    expect(returned.single.target, _lead);
  });

  testWidgets('WhatsApp opens the chat with the country code', (tester) async {
    await launcher.whatsapp(_lead);
    expect(opened.single.toString(), 'https://wa.me/971501234567');
    _leaveAndReturn(tester);
    expect(returned.single.isCall, isFalse);
  });

  testWidgets('a failed launch says so and asks nothing', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    answer = false;
    await launcher.call(_lead);
    await tester.pump();
    expect(find.text('Could not open the phone app'), findsOneWidget);
    _leaveAndReturn(tester);
    expect(returned, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('nothing is asked after the form is closed', (tester) async {
    await launcher.call(_lead);
    launcher.dispose();
    _leaveAndReturn(tester);
    expect(returned, isEmpty);
  });

  group('saving', () {
    late CrmTimelineController timeline;
    CrmContactOutcome outcome({bool isCall = true}) => CrmContactOutcome(
      target: _lead,
      isCall: isCall,
      startedAt: DateTime(2026, 12, 25, 9, 5, 7),
    );
    setUp(
      () => timeline = CrmTimelineController(doctype: 'CRM Lead', name: 'L1'),
    );

    test('a call is logged; its text goes to a note, not to the log', () async {
      final call = outcome();
      expect(
        await call.save(timeline, status: 'Completed', text: 'Wants a quote'),
        isNull,
      );
      final log = crmApi.of('create', 'CRM Call Log').single.data;
      expect(log.remove('id'), isNotEmpty);
      expect(log, {
        'from': '+971500000001',
        'to': '050 123 4567',
        'type': 'Outgoing',
        'status': 'Completed',
        'caller': kCrmMe,
        'start_time': '2026-12-25 09:05:07',
        'reference_doctype': 'CRM Lead',
        'reference_docname': 'L1',
      });
      final note = crmApi.of('create', 'FCRM Note').single.data;
      expect(note['content'], contains('Wants a quote'));
      expect(note['reference_docname'], 'L1');
    });

    test('ids differ between calls', () async {
      await outcome().save(timeline, status: 'Busy', text: '');
      await outcome().save(timeline, status: 'Busy', text: '');
      final ids = crmApi.of('create', 'CRM Call Log').map((r) => r.data['id']);
      expect(ids.toSet(), hasLength(2));
      expect(crmApi.of('create', 'FCRM Note'), isEmpty);
    });

    test('a failed note is retried without a second call log', () async {
      final call = outcome();
      crmApi.before = (r) async {
        if (r.target == 'FCRM Note') throw crmError(500, message: 'Busy');
      };
      expect(await call.save(timeline, status: 'Busy', text: 'x'), 'Busy');
      crmApi.before = null;
      expect(await call.save(timeline, status: 'Busy', text: 'x'), isNull);
      expect(crmApi.of('create', 'CRM Call Log'), hasLength(1));
    });

    test('a log that was saved although no answer came is not a failure',
        () async {
      final call = outcome();
      var status = 0;
      crmApi.before = (r) async {
        if (r.target != 'CRM Call Log') return;
        throw status++ == 0 ? crmError(null) : crmError(409);
      };
      expect(await call.save(timeline, status: 'Busy', text: ''), isNotNull);
      expect(await call.save(timeline, status: 'Busy', text: ''), isNull);
      final ids = crmApi.of('create', 'CRM Call Log').map((r) => r.data['id']);
      expect(ids.toSet(), hasLength(1));
    });

    test('WhatsApp saves a note only', () async {
      final chat = outcome(isCall: false);
      expect(await chat.save(timeline, text: ''), 'Write something first');
      expect(await chat.save(timeline, text: 'Sent catalogue'), isNull);
      expect(crmApi.of('create', 'CRM Call Log'), isEmpty);
      expect(crmApi.of('create', 'FCRM Note'), hasLength(1));
    });

    test('the own number is asked once and kept per user', () async {
      final auth = Get.find<AuthenticationController>();
      auth.currentUser.value = auth.currentUser.value!.copyWith(mobileNo: '');
      crmApi.docs['User'] = [
        {'name': kCrmMe, 'mobile_no': ''},
      ];
      final call = outcome();
      expect(await call.ownNumber(), '');
      expect(
        await call.save(timeline, status: 'Busy', text: ''),
        'Enter your phone number',
      );
      expect(
        await call.save(
          timeline,
          status: 'Busy',
          text: '',
          typedNumber: '0551112222',
        ),
        isNull,
      );
      expect(crmApi.of('create', 'CRM Call Log').single.data['from'],
          '0551112222');
      expect(await outcome().ownNumber(), '0551112222');
      expect(Get.find<StorageService>().getCrmOwnNumber('other'), isNull);
    });
  });
}
