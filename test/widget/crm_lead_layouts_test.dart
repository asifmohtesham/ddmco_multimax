// The three layouts of the lead form, and what is recorded after a call.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/user_model.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_layout.dart';
import 'package:multimax/app/modules/theme/theme_controller.dart';
import 'package:multimax/app/modules/user_area/user_area_controller.dart';
import 'package:multimax/app/modules/user_area/user_area_screen.dart';

import '../support/crm_test_kit.dart';

const _activities = 'crm.api.activities.get_activities';

Map<String, Object?> _task(
  Object name,
  String title,
  DateTime due, {
  String to = kCrmMe,
  String status = 'Todo',
}) => {
  'name': name,
  'title': title,
  'status': status,
  'due_date': '$due'.split('.').first,
  'assigned_to': to,
  'modified': '1',
};

void main() {
  final late = DateTime.now().subtract(const Duration(days: 2));

  void answer({
    List<Object> activities = const [],
    List<Object> notes = const [],
    List<Object> tasks = const [],
  }) {
    crmApi.messages[_activities] = [activities, [], notes, tasks, []];
    crmApi.docs['CRM Task'] = [
      for (final task in tasks) Map<String, dynamic>.from(task as Map),
    ];
    crmApi.docs['FCRM Note'] = [
      for (final note in notes) Map<String, dynamic>.from(note as Map),
    ];
  }

  setUp(() {
    setUpCrm();
    crmApi.docs['CRM Lead'] = [
      {
        'name': 'L1',
        'first_name': 'Ali',
        'lead_name': 'Ali Test',
        'organization': 'Acme Trading',
        'mobile_no': '+12025550143',
        'lead_owner': kCrmMe,
        'status': 'New',
        'modified': '1',
      },
    ];
    answer(
      activities: [
        {
          'activity_type': 'creation',
          'creation': '2026-12-01 09:00:00',
          'owner': kCrmMe,
          'data': 'created this lead',
        },
      ],
      notes: [
        {
          'name': 'N1',
          'title': 'First visit',
          'content': '<p>Wants belts</p>',
          'modified': '2026-12-02 10:00:00',
          'owner': kCrmMe,
        },
      ],
      tasks: [_task(7, 'Call Ali', late)],
    );
  });
  tearDown(Get.reset);

  Future<CrmLeadFormController> open(
    WidgetTester tester,
    CrmLeadLayout layout, {
    String mode = 'view',
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    useLeadLayout(layout);
    await openCrm(
      tester,
      AppRoutes.CRM_LEAD_FORM,
      arguments: {'name': mode == 'new' ? '' : 'L1', 'mode': mode},
      brightness: brightness,
      textScale: textScale,
    );
    return Get.find<CrmLeadFormController>();
  }

  Future<CrmContactOutcome> comeBack(
    WidgetTester tester,
    CrmLeadFormController form, {
    bool isCall = true,
  }) async {
    final outcome = CrmContactOutcome(
      target: form.contactTarget(form.record.value!),
      isCall: isCall,
      startedAt: DateTime.now(),
    );
    form.onContactReturn(outcome);
    await tester.pumpAndSettle();
    return outcome;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.hitTestable().evaluate().isEmpty) {
      // In the middle: the header covers the top of the list.
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
      await tester.pumpAndSettle();
    }
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Iterable<CrmRequest> saved(String doctype) =>
      crmApi.requests.where(
        (r) =>
            r.target == doctype && (r.verb == 'create' || r.verb == 'update'),
      );

  group('the choice of layout', () {
    testWidgets('starts with the call card and changes an open lead', (
      tester,
    ) async {
      expect(CrmLeadLayout.saved, CrmLeadLayout.tabs);
      final form = await open(tester, CrmLeadLayout.callCard);
      expect(find.text('Call Ali'), findsWidgets);
      expect(find.byType(Tab), findsNothing);
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Change layout'));
      await tap(tester, find.text('Tabs and dock'));
      expect(form.layout.value, CrmLeadLayout.tabs);
      expect(find.byType(Tab), findsNWidgets(4));
      expect(CrmLeadLayout.saved, CrmLeadLayout.tabs);
    });

    testWidgets('is kept for each user', (tester) async {
      useLeadLayout(CrmLeadLayout.timeline);
      final auth = Get.find<AuthenticationController>();
      final me = auth.currentUser.value;
      expect(CrmLeadLayout.saved, CrmLeadLayout.timeline);
      auth.currentUser.value = User(
        id: 'other@example.test',
        name: 'Other',
        email: 'other@example.test',
        roles: const [],
      );
      expect(CrmLeadLayout.saved, CrmLeadLayout.callCard);
      auth.currentUser.value = me;
      expect(CrmLeadLayout.saved, CrmLeadLayout.timeline);
    });
  });

  testWidgets('rights that arrive late are not missed', (tester) async {
    crmApi.docs['CRM Lead']!.single['mobile_no'] = '';
    crmPermissions.denied.addAll(['write', 'create']);
    await open(tester, CrmLeadLayout.callCard);
    expect(find.text('Add number'), findsNothing);
    crmPermissions.denied.clear();
    await tester.pumpAndSettle();
    expect(find.text('Add number'), findsOneWidget);
    await tap(tester, find.byTooltip('More'));
    expect(find.text('Convert to deal'), findsOneWidget);
  });

  testWidgets('the Account page changes the layout too', (tester) async {
    Get.put(ThemeController());
    Get.put(UserAreaController());
    await tester.pumpWidget(const GetMaterialApp(home: UserAreaScreen()));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Lead screen'));
    await tap(tester, find.text('One timeline'));
    expect(CrmLeadLayout.saved, CrmLeadLayout.timeline);
    expect(find.text('One timeline'), findsOneWidget);
    crmPermissions.denied.add('read');
    await tester.pumpAndSettle();
    expect(find.text('Lead screen'), findsNothing);
  });

  for (final layout in CrmLeadLayout.values) {
    group('${layout.name}:', () {
      testWidgets('a call is logged and the follow-up moves', (tester) async {
        final form = await open(tester, layout);
        await comeBack(tester, form);
        await tap(tester, find.text('No answer'));
        if (layout == CrmLeadLayout.callCard) {
          expect(find.text('When next?'), findsOneWidget);
          await tap(tester, find.textContaining('Tomorrow').last);
        } else {
          await tap(tester, find.textContaining('Tomorrow').last);
          await tap(tester, find.text('Save'));
        }
        expect(saved('CRM Call Log').single.data['status'], 'No Answer');
        final task = saved('CRM Task').single;
        expect((task.verb, task.name), ('update', '7'));
        expect(task.data['due_date'], isNotNull);
        expect(form.draft.value, isNull);
      });

      testWidgets('an answered call finishes the follow-up', (tester) async {
        final form = await open(tester, layout);
        await comeBack(tester, form);
        await tap(tester, find.text('Answered'));
        await tap(
          tester,
          find.text(
            layout == CrmLeadLayout.callCard ? 'No follow-up' : 'Save',
          ),
        );
        expect(saved('CRM Call Log').single.data['status'], 'Completed');
        expect(saved('CRM Task').single.data['status'], 'Done');
      });

      testWidgets('after a failed follow-up only that is sent again', (
        tester,
      ) async {
        answer();
        final form = await open(tester, layout);
        await comeBack(tester, form);
        crmApi.before = (r) async {
          if (r.target == 'CRM Task') throw crmError(500, message: 'Busy');
        };
        await tap(tester, find.text('Answered'));
        await tester.enterText(find.byType(TextField).last, 'Wants a quote');
        await tap(tester, find.textContaining('Tomorrow').last);
        if (layout != CrmLeadLayout.callCard) {
          await tap(tester, find.text('Save'));
        }
        expect(
          find.textContaining('The call is logged, but the follow-up'),
          findsOneWidget,
        );
        crmApi.before = null;
        await tap(tester, find.text('Try again'));
        expect(saved('CRM Call Log'), hasLength(1));
        expect(saved('FCRM Note'), hasLength(1));
        // Refused once, then made.
        expect(crmApi.of('create', 'CRM Task'), hasLength(2));
        expect(crmApi.docs['CRM Task'], hasLength(1));
      });

      testWidgets('a chat is noted, not logged as a call', (tester) async {
        final form = await open(tester, layout);
        await comeBack(tester, form, isCall: false);
        expect(find.text('No answer'), findsNothing);
        await tester.enterText(find.byType(TextField).last, 'Sent prices');
        await tap(
          tester,
          find.text(
            layout == CrmLeadLayout.callCard ? 'No follow-up' : 'Save',
          ),
        );
        expect(saved('CRM Call Log'), isEmpty);
        expect(saved('FCRM Note'), hasLength(1));
      });

      testWidgets('Back asks before it drops a typed note', (tester) async {
        final form = await open(tester, layout);
        await comeBack(tester, form);
        if (layout == CrmLeadLayout.callCard) {
          await tap(tester, find.text('Answered'));
        }
        await tester.enterText(find.byType(TextField).last, 'Wants a quote');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        if (layout == CrmLeadLayout.callCard) {
          // Back goes to the first question and keeps the text.
          expect(find.text('How did it go?'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(find.text('Discard this note?'), findsOneWidget);
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.text('Wants a quote'), findsNothing);
        expect(saved('CRM Call Log'), isEmpty);
        expect(Get.currentRoute, AppRoutes.CRM_LEAD_FORM);
      });

      testWidgets('is edited and saved from the bottom', (tester) async {
        final form = await open(tester, layout);
        await tap(tester, find.byTooltip('Edit'));
        expect(find.byTooltip('More'), findsNothing);
        form.setValue('organization', 'Beta Stores');
        await tester.pumpAndSettle();
        await tap(tester, find.text('Save'));
        expect(saved('CRM Lead').single.data['organization'], 'Beta Stores');
        expect(form.isEditable, isFalse);
      });

      testWidgets('Cancel asks, then puts the old values back', (tester) async {
        final form = await open(tester, layout);
        await tap(tester, find.byTooltip('Edit'));
        form.setValue('organization', 'Beta Stores');
        await tester.pumpAndSettle();
        await tap(tester, find.text('Cancel'));
        expect(form.isEditable, isTrue);
        await tap(tester, find.text('Discard Changes'));
        expect(form.isEditable, isFalse);
        expect(form.value('organization'), 'Acme Trading');
        expect(saved('CRM Lead'), isEmpty);
      });

      testWidgets('a history that fails can be read again', (tester) async {
        crmApi.before = (r) async {
          if (r.target == _activities) throw crmError(500, message: 'Busy');
        };
        await open(tester, layout);
        expect(find.text('Busy'), findsOneWidget);
        crmApi.before = null;
        await tap(tester, find.text('Retry'));
        expect(find.text('Follow-up overdue'), findsOneWidget);
      });

      testWidgets('an empty history offers a follow-up', (tester) async {
        answer();
        await open(tester, layout);
        await tap(tester, find.text('Set follow-up'));
        await tap(tester, find.textContaining('Tomorrow'));
        final task = crmApi.of('create', 'CRM Task').single.data;
        expect(task['title'], 'Call Ali');
        expect(task['assigned_to'], kCrmMe);
        expect(task['reference_docname'], 'L1');
      });

      testWidgets('without the right to change, nothing offers to', (
        tester,
      ) async {
        crmPermissions.denied.addAll(['write', 'create']);
        await open(tester, layout);
        expect(find.byTooltip('Change stage'), findsNothing);
        expect(find.byTooltip('Edit'), findsNothing);
        await tap(tester, find.byTooltip('More'));
        expect(find.text('Reassign'), findsNothing);
        expect(find.text('Convert to deal'), findsNothing);
        expect(find.text('Change layout'), findsOneWidget);
      });

      testWidgets('a lost lead says why', (tester) async {
        crmApi.docs['CRM Lead']!.single.addAll({
          'status': 'Junk',
          'lost_reason': 'Pricing',
        });
        await open(tester, layout);
        expect(find.textContaining('Lost: Pricing'), findsOneWidget);
        expect(find.text('Reopen'), findsOneWidget);
      });

      for (final brightness in Brightness.values) {
        testWidgets('fits large text, ${brightness.name}', (tester) async {
          final form = await open(
            tester,
            layout,
            brightness: brightness,
            textScale: 2,
          );
          expect(tester.takeException(), isNull);
          await comeBack(tester, form);
          expect(tester.takeException(), isNull);
          await tap(tester, find.text('Answered'));
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('a new lead has fields, Cancel and Save', (tester) async {
        await open(tester, layout, mode: 'new');
        expect(find.byType(TextField), findsWidgets);
        expect(find.text('Save'), findsOneWidget);
        await tap(tester, find.text('Cancel'));
        expect(find.text('Start page'), findsOneWidget);
      });
    });
  }

  testWidgets('call card: Back closes a section before the lead', (
    tester,
  ) async {
    final form = await open(tester, CrmLeadLayout.callCard);
    await tap(tester, find.text('Notes'));
    expect(form.section.value, CrmLeadSection.notes);
    expect(find.text('Add note'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(form.section.value, isNull);
    expect(Get.currentRoute, AppRoutes.CRM_LEAD_FORM);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Start page'), findsOneWidget);
  });

  testWidgets('the timeline filters its history', (tester) async {
    await open(tester, CrmLeadLayout.timeline);
    expect(find.text('First visit'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Tasks'));
    expect(find.text('First visit'), findsNothing);
    expect(find.text('Call Ali'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Notes'));
    expect(find.text('First visit'), findsOneWidget);
    expect(find.text('Follow-up overdue'), findsNothing);
  });

  testWidgets('finishing a follow-up can be undone', (tester) async {
    await open(tester, CrmLeadLayout.callCard);
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(saved('CRM Task').last.data['status'], 'Done');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(saved('CRM Task').last.data['status'], isNot('Done'));
  });

  testWidgets('a second tap on Save sends nothing twice', (tester) async {
    answer();
    final form = await open(tester, CrmLeadLayout.timeline);
    await comeBack(tester, form);
    final draft = form.draft.value!;
    draft.choose('Completed');
    draft.due.value = DateTime.now().add(const Duration(days: 1));
    await Future.wait([draft.save(), draft.save()]);
    await tester.pumpAndSettle();
    expect(saved('CRM Call Log'), hasLength(1));
    expect(crmApi.of('create', 'CRM Task'), hasLength(1));
  });

  testWidgets('a note being typed is safe from Open deal and Reassign', (
    tester,
  ) async {
    crmApi.docs['CRM Lead']!.single['converted'] = 1;
    crmApi.docs['CRM Deal'] = [
      {'name': 'D1', 'lead': 'L1', 'modified': '1'},
    ];
    final form = await open(tester, CrmLeadLayout.timeline);
    await comeBack(tester, form);
    await tester.enterText(find.byType(TextField).last, 'Wants a quote');
    await form.openDeal();
    await form.chooseOwner();
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(Get.currentRoute, AppRoutes.CRM_LEAD_FORM);
    expect(find.text('Wants a quote'), findsOneWidget);
    expect(find.text('Reassign to'), findsNothing);
  });

  testWidgets('a follow-up the user has not seen is not finished unasked', (
    tester,
  ) async {
    crmApi.before = (r) async {
      if (r.target == _activities) throw crmError(500, message: 'Busy');
    };
    final form = await open(tester, CrmLeadLayout.timeline);
    await comeBack(tester, form);
    crmApi.before = null;
    await tap(tester, find.text('Answered'));
    await tap(tester, find.text('Save'));
    expect(find.textContaining('There is already a follow-up'), findsOneWidget);
    expect(saved('CRM Task'), isEmpty);
    expect(saved('CRM Call Log'), isEmpty);
    await tap(tester, find.textContaining('Finish'));
    await tap(tester, find.text('Save'));
    expect(saved('CRM Call Log'), hasLength(1));
    expect(saved('CRM Task'), isEmpty);
  });

  testWidgets('a follow-up that turns up while saving is left alone', (
    tester,
  ) async {
    answer();
    final form = await open(tester, CrmLeadLayout.timeline);
    await comeBack(tester, form);
    answer(tasks: [_task(9, 'From a colleague', late)]);
    await tap(tester, find.text('Answered'));
    await tap(tester, find.text('Save'));
    expect(saved('CRM Call Log'), hasLength(1));
    expect(saved('CRM Task'), isEmpty);
  });

  testWidgets('stages that arrive after the lead still show it is lost', (
    tester,
  ) async {
    crmApi.docs['CRM Lead']!.single.addAll({
      'status': 'Junk',
      'lost_reason': 'Pricing',
    });
    crmApi.before = (r) async {
      if (r.target == 'CRM Lead Status') {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    };
    useLeadLayout(CrmLeadLayout.callCard);
    await openCrm(
      tester,
      AppRoutes.CRM_LEAD_FORM,
      arguments: const {'name': 'L1', 'mode': 'view'},
      settle: false,
    );
    expect(find.text('Ali Test'), findsWidgets);
    expect(find.text('Reopen'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Reopen'), findsOneWidget);
  });

  testWidgets("a colleague's lead asks who follows up", (tester) async {
    answer();
    crmApi.docs['CRM Lead']!.single['lead_owner'] = 'sara@example.test';
    final form = await open(tester, CrmLeadLayout.timeline);
    await comeBack(tester, form);
    expect(find.text('For you'), findsOneWidget);
    await tap(tester, find.text('Someone else'));
    await tap(tester, find.text('Sara').last);
    expect(find.text('For Sara'), findsOneWidget);
  });
}
