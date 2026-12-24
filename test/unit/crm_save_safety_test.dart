import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

import '../support/crm_test_kit.dart';

/// Text and records that must survive slow or lost answers.
void main() {
  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {'name': 'L1', 'first_name': 'Sam ', 'status': 'New', 'modified': '1'},
    ];
    crmApi.docs['CRM Task'] = [
      {'name': 1, 'title': 'First', 'status': 'Todo', 'modified': '1'},
    ];
  });
  tearDown(Get.reset);

  Future<CrmLeadFormController> open(
    WidgetTester tester, {
    bool isNew = false,
  }) async {
    await openCrm(
      tester,
      AppRoutes.CRM_LEAD_FORM,
      arguments: {'name': isNew ? '' : 'L1', 'mode': isNew ? 'new' : 'view'},
    );
    return Get.find<CrmLeadFormController>();
  }

  Completer<void> hold(String verb) {
    final gate = Completer<void>();
    crmApi.before = (r) async {
      if (r.verb == verb) await gate.future;
    };
    return gate;
  }

  for (final isNew in [false, true]) {
    testWidgets('text typed during a save stays unsaved, new: $isNew', (
      tester,
    ) async {
      final form = await open(tester, isNew: isNew);
      form
        ..edit()
        ..setValue('first_name', 'Sam')
        ..setValue('organization', 'Acme');
      final gate = hold(isNew ? 'create' : 'update');
      form.save();
      await tester.pump();
      form
        ..setValue('organization', 'Acme Trading')
        ..setValue('job_title', 'Buyer');
      gate.complete();
      await tester.pumpAndSettle();
      expect(form.value('organization'), 'Acme Trading');
      expect(form.value('job_title'), 'Buyer');
      expect(form.isDirty.value, isTrue);
      expect(form.mode.value, 'edit');
      await form.save();
      await tester.pumpAndSettle();
      expect(crmApi.of('update').last.data['organization'], 'Acme Trading');
      expect(crmApi.of('create', 'CRM Lead'), hasLength(isNew ? 1 : 0));
      expect(form.isDirty.value, isFalse);
      expect(form.mode.value, 'view');
    });
  }

  testWidgets('spaces around a stored value are not a change', (tester) async {
    final form = await open(tester);
    expect(form.isDirty.value, isFalse);
  });

  testWidgets('an unanswered create warns that it may be saved', (
    tester,
  ) async {
    final form = await open(tester, isNew: true);
    form.setValue('first_name', 'Sam');
    crmApi.before = (r) async {
      if (r.verb == 'create') throw crmError(null);
    };
    await form.save();
    await tester.pump();
    expect(find.textContaining('may already be saved'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  test('an unanswered new note warns too, an edit does not', () async {
    final timeline = CrmTimelineController(doctype: 'CRM Lead', name: 'L1');
    crmApi.before = (_) async => throw crmError(null);
    expect(
      await timeline.saveNote(title: '', text: 'x'),
      contains('may already be saved'),
    );
    expect(
      await timeline.saveNote(name: 'N1', title: '', text: 'x'),
      isNot(contains('may already be saved')),
    );
  });

  test('a note stays "saving" until the notes are read again', () async {
    final timeline = CrmTimelineController(doctype: 'CRM Lead', name: 'L1');
    final gate = hold('call');
    final first = timeline.saveNote(title: '', text: 'Hello');
    await pumpEventQueue();
    expect(timeline.isSavingNote.value, isTrue);
    expect(await timeline.saveNote(title: '', text: 'Hello'), 'Still saving');
    gate.complete();
    expect(await first, isNull);
    expect(crmApi.of('create', 'FCRM Note'), hasLength(1));
  });

  testWidgets('losing a reassigned lead closes it, not the page above', (
    tester,
  ) async {
    final form = await open(tester);
    final gate = Completer<void>();
    crmApi.before = (r) async {
      if (r.verb == 'update') await gate.future;
      if (r.verb == 'get' && r.target == 'CRM Lead') throw crmError(403);
    };
    form.reassign('sara@example.test', 'Sara');
    Get.toNamed(
      AppRoutes.CRM_TASK_FORM,
      arguments: const {'name': '1', 'mode': 'view'},
    );
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('First'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsOneWidget);
  });
}
