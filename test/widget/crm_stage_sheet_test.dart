// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_sheet.dart';

const _stages = [
  CrmStatus(name: 'New', type: 'Open'),
  CrmStatus(name: 'Contacted', type: 'Ongoing'),
  CrmStatus(name: 'Junk', type: 'Lost'),
];

void main() {
  StageChoice? choice;
  bool closed = false;

  Future<void> open(
    WidgetTester tester, {
    Future<List<String>> Function()? reasons,
    double textScale = 1,
  }) async {
    choice = null;
    closed = false;
    await tester.pumpWidget(GetMaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const Scaffold(),
    ));
    showCrmStageSheet(
      stages: _stages,
      current: 'New',
      lostReasons: reasons ?? () async => ['Other', 'Pricing'],
    ).then((value) {
      choice = value;
      closed = true;
    });
    await tester.pumpAndSettle();
  }

  tearDown(Get.reset);

  testWidgets('an ordinary stage is chosen with one tap', (tester) async {
    await open(tester);
    await tester.tap(find.text('Contacted'));
    await tester.pumpAndSettle();
    expect(choice!.stage.name, 'Contacted');
  });

  testWidgets('the current stage closes the sheet without a change', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(choice, isNull);
  });

  testWidgets('a Lost stage asks why, and "Other" asks for a note', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Junk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set to Junk'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a reason'), findsOneWidget);
    await tester.tap(find.text('Other'));
    await tester.tap(find.text('Set to Junk'));
    await tester.pumpAndSettle();
    expect(find.text('Add a note for "Other"'), findsOneWidget);
    expect(closed, isFalse);
    await tester.enterText(find.byType(TextField), 'Moved away');
    await tester.tap(find.text('Set to Junk'));
    await tester.pumpAndSettle();
    expect((choice!.lostReason, choice!.lostNotes), ('Other', 'Moved away'));
  });

  testWidgets('reasons that do not load can be asked for again', (
    tester,
  ) async {
    var fail = true;
    await open(tester,
        reasons: () async => fail ? throw StateError('x') : ['Pricing']);
    await tester.tap(find.text('Junk'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load the reasons'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Pricing'), findsOneWidget);
  });

  testWidgets('fits large text', (tester) async {
    await open(tester, textScale: 2);
    await tester.tap(find.text('Junk'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
