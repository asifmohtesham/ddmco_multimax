import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_binding.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_screen.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_next_step.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_stage_track.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';
import 'package:multimax/main.dart';

class _UnusedApiProvider extends Fake implements ApiProvider {}

WorkflowAction _action(String label, String next, [String? icon]) =>
    WorkflowAction.fromTransition({
      'action': label,
      'next_state': next,
      'custom_action_icon': icon,
    })!;

final _dispatch = _action(
  'Out for Delivery',
  'Out for Delivery',
  'local_shipping',
);
final _pickUp = _action('Pick up', 'Delivered', 'storefront');
final _undo = _action('Undo', 'Pending', 'undo');
final _unknown = _action('Put on Hold', 'On Hold');

class _Provider extends PosUploadProvider {
  String status = 'To Deliver';
  List<WorkflowAction> actions = [_undo, _dispatch, _pickUp];
  bool missing = false;
  Completer<List<WorkflowAction>>? pendingActions;
  Object? applyError;
  int lines = 40;

  Map<String, dynamic> _pos(String name) => {
    'name': name,
    'customer': 'Made-up Trading',
    'status': status,
    'modified': '2026-12-01 10:00:00',
    'items': [
      for (var i = 1; i <= lines; i++)
        {'idx': i, 'item_name': 'Line $i', 'quantity': i, 'rate': 1},
    ],
  };

  @override
  Future<Response> getPosUpload(String name) async {
    if (missing) throw StateError('offline');
    return Response(
      requestOptions: RequestOptions(),
      statusCode: 200,
      data: {'data': _pos(name)},
    );
  }

  @override
  Future<List<WorkflowAction>> getDeliveryActions(String name) async =>
      await pendingActions?.future ?? actions;

  @override
  Future<PosUpload> applyDeliveryAction(
    PosUpload upload,
    WorkflowAction action,
    Map<String, String> values,
  ) async {
    if (applyError case final error?) throw error;
    status = action.nextState;
    return PosUpload.fromJson(_pos(upload.name));
  }

  @override
  Future<void> loadWorkflowStates() async {}
  @override
  Future<Map<String, dynamic>?> getDeliveryDocinfo(String name) async => null;
  @override
  Future<bool> canWrite(String name) async => true;
  @override
  Future<bool> canWriteStatusField(Set<String> userRoles) async => true;
}

class _OfflineForm extends PosUploadFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

const _statusBar = 24.0;
const _collapsed = _statusBar + DocTypeFormHeader.collapsedHeight;

void main() {
  late _Provider provider;
  setUp(() {
    Get.testMode = true;
    Get.put<ApiProvider>(_UnusedApiProvider());
    provider = _Provider();
  });
  tearDown(Get.reset);

  Future<PosUploadFormController> pumpForm(
    WidgetTester tester, {
    String name = 'KA-1',
    Brightness brightness = Brightness.light,
    double textScale = 1,
    Size size = const Size(400, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: _statusBar);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: brightness == Brightness.dark
            ? buildAppTheme(AppScheme.dark, Brightness.dark)
            : buildAppTheme(AppScheme.light, Brightness.light),
        home: const Scaffold(),
        getPages: [
          GetPage(
            name: '/pos',
            page: () => const PosUploadFormScreen(),
            binding: PosUploadFormBinding(),
          ),
        ],
      ),
    );
    Get.put<PosUploadProvider>(provider);
    Get.lazyPut<PosUploadFormController>(_OfflineForm.new);
    Get.toNamed<void>('/pos', arguments: {'name': name, 'mode': 'edit'});
    await tester.pumpAndSettle();
    return Get.find<PosUploadFormController>();
  }

  ScrollController scroller(WidgetTester tester) => tester
      .widget<CustomScrollView>(find.byType(CustomScrollView))
      .controller!;
  Future<void> scrollTo(WidgetTester tester, double offset) async {
    scroller(tester).jumpTo(offset);
    await tester.pumpAndSettle();
  }

  PosUploadPinned stage(WidgetTester tester) =>
      tester.widget<PosUploadPinnedBar>(find.byType(PosUploadPinnedBar)).pinned;
  final bar = find.byType(PosUploadPinnedBar);
  Finder inBar(Finder finder) => find.descendant(of: bar, matching: finder);
  final card = find.byType(PosUploadNextStepCard);
  Finder inCard(Finder finder) => find.descendant(of: card, matching: finder);
  double tabsTop(WidgetTester tester) =>
      tester.getTopLeft(find.byType(TabBar)).dy;

  test('the main action goes forward and is never picked by name', () {
    expect(primaryDeliveryAction([_undo, _dispatch, _pickUp]), _dispatch);
    expect(primaryDeliveryAction([_undo]), isNull);
    expect(primaryDeliveryAction([_unknown]), isNull);
    expect(primaryDeliveryAction(const []), isNull);
  });

  for (final (status, step) in [
    ('Pending', 1),
    ('To Deliver', 4),
    ('Out for Delivery', 5),
    ('Delivered', 6),
    ('Completed', 7),
  ]) {
    testWidgets('$status is on the track', (tester) async {
      provider.status = status;
      await pumpForm(tester);
      expect(find.text('Step $step of 7'), findsOneWidget);
      expect(find.text('Made-up Trading'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final status in ['Cancelled', 'On Hold']) {
    testWidgets('$status stands alone, without a track', (tester) async {
      provider.status = status;
      await pumpForm(tester);
      final track = find.byType(PosUploadStageTrack);
      expect(
        find.descendant(of: track, matching: find.text(status)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: track,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is OrderTrack ||
                widget is OrderStepper ||
                widget is OrderSteps,
          ),
        ),
        findsNothing,
      );
      expect(find.textContaining('Step '), findsNothing);
      expect(
        inCard(find.text(status == 'Cancelled' ? 'Status' : 'Next step')),
        findsOneWidget,
      );
    });
  }

  for (final (name, size, wide) in [
    ('a phone', const Size(412, 915), false),
    ('just below the limit', const Size(599, 900), false),
    ('a small tablet', const Size(600, 960), true),
    ('a tablet on its side', const Size(1280, 800), true),
    ('a phone on its side', const Size(915, 412), true),
  ]) {
    testWidgets('the stages on $name', (tester) async {
      await pumpForm(tester, size: size);
      Finder inTrack(Type type) => find.descendant(
        of: find.byType(PosUploadStageTrack),
        matching: find.byType(type),
      );
      expect(inTrack(OrderStepper), wide ? findsOneWidget : findsNothing);
      expect(inTrack(OrderSteps), wide ? findsNothing : findsOneWidget);
      expect(find.text('Step 4 of 7'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The line under the header is the same everywhere.
      await scrollTo(tester, 900);
      expect(inBar(find.byType(OrderTrack)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the header shrinks to a track line, then to the action', (
    tester,
  ) async {
    await pumpForm(tester);
    expect(stage(tester), PosUploadPinned.none);
    expect(bar.hitTestable(), findsNothing);

    // Every step of the way the tabs stay below the bar, and never jump.
    final trackBottom = tester
        .getBottomLeft(find.byType(PosUploadStageTrack))
        .dy;
    final seen = <PosUploadPinned>{};
    var last = tabsTop(tester);
    for (var offset = 0.0; offset <= 900; offset += 10) {
      await scrollTo(tester, offset);
      final now = stage(tester);
      seen.add(now);
      expect(
        now != PosUploadPinned.none,
        trackBottom - offset <= _collapsed + 0.01,
        reason: 'at $offset',
      );
      final top = tabsTop(tester);
      expect(top, lessThanOrEqualTo(last), reason: 'at $offset');
      expect(last - top, lessThanOrEqualTo(10.01), reason: 'at $offset');
      if (now == PosUploadPinned.action) {
        expect(top, _collapsed + PosUploadPinnedBar.height);
      }
      last = top;
    }
    expect(seen, PosUploadPinned.values.toSet());

    expect(tester.getTopLeft(bar).dy, _collapsed);
    expect(inBar(find.text('To Deliver')), findsOneWidget);
    expect(inBar(find.text('Out for Delivery')), findsOneWidget);
    expect(inBar(find.text('Pick up')), findsNothing);

    await tester.tap(inBar(find.byType(AsyncFilledButton)));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('without a main action the bar has no button', (tester) async {
    provider.actions = [_undo, _unknown];
    await pumpForm(tester);
    expect(inCard(find.text('Undo')), findsOneWidget);
    expect(inCard(find.text('Put on Hold')), findsOneWidget);
    await scrollTo(tester, 900);
    expect(stage(tester), PosUploadPinned.action);
    expect(inBar(find.byType(AsyncFilledButton)), findsNothing);
    expect(inBar(find.text('To Deliver')), findsOneWidget);
  });

  testWidgets('a refused action scrolls back to its reason', (tester) async {
    provider.applyError = StateError('refused');
    final controller = await pumpForm(tester);
    await scrollTo(tester, 900);
    await controller.runDeliveryAction(_dispatch, (_) async => {});
    await tester.pumpAndSettle();
    expect(scroller(tester).offset, 0);
    expect(inCard(find.byTooltip('Dismiss')), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(controller.deliveryActionNotice.value, isNull);
    expect(find.byTooltip('Dismiss'), findsNothing);
  });

  testWidgets('actions stay in place, disabled, while they are read again', (
    tester,
  ) async {
    final controller = await pumpForm(tester);
    final height = tester.getSize(card).height;
    provider.pendingActions = Completer();
    final reload = controller.fetchPosUpload();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getSize(card).height, height);
    expect(inCard(find.byType(LinearProgressIndicator)), findsOneWidget);
    final button = tester.widget<FilledButton>(
      inCard(
        find.descendant(
          of: find.byKey(ValueKey(_dispatch)),
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        ),
      ),
    );
    expect(button.onPressed, isNull);
    provider.pendingActions!.complete([_pickUp]);
    await reload;
    await tester.pumpAndSettle();
    expect(inCard(find.text('Pick up')), findsOneWidget);
    expect(inCard(find.text('Out for Delivery')), findsNothing);
  });

  testWidgets('a tab opens under the pinned bar and a search keeps it there', (
    tester,
  ) async {
    await pumpForm(tester);
    await scrollTo(tester, 1500);
    const pinned = _collapsed + PosUploadPinnedBar.height;
    expect(tabsTop(tester), pinned);
    await tester.tap(find.widgetWithText(Tab, 'Details'));
    await tester.pumpAndSettle();
    expect(tabsTop(tester), pinned);
    expect(find.byType(OrderProgressCard).hitTestable(), findsOneWidget);

    // Swiping goes between the tabs too.
    await tester.fling(
      find.byType(OrderProgressCard),
      const Offset(300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Line 1'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Line 40');
    await tester.pumpAndSettle();
    expect(tabsTop(tester), pinned);
    expect(find.text('No results'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nothing like it');
    await tester.pumpAndSettle();
    expect(tabsTop(tester), pinned);
    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Line 1'), findsOneWidget);
  });

  testWidgets('no lines, and a document that cannot be read', (tester) async {
    provider.lines = 0;
    await pumpForm(tester);
    await scrollTo(tester, 200);
    expect(find.text('No items'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();

    provider.missing = true;
    Get.lazyPut<PosUploadFormController>(_OfflineForm.new);
    Get.toNamed<void>('/pos', arguments: {'name': 'KA-2', 'mode': 'edit'});
    await tester.pumpAndSettle();
    expect(find.text('POS Upload not found.'), findsOneWidget);
    provider.missing = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Step 4 of 7'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('large text on a narrow phone, ${brightness.name}', (
      tester,
    ) async {
      await pumpForm(
        tester,
        brightness: brightness,
        textScale: 2,
        size: const Size(320, 700),
      );
      expect(tester.takeException(), isNull);
      for (final offset in [150.0, 300.0, 450.0, 600.0, 900.0, 1500.0]) {
        await scrollTo(tester, offset);
        expect(tester.takeException(), isNull, reason: 'at $offset');
      }
      expect(stage(tester), PosUploadPinned.action);
    });
  }
}
