import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_binding.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_screen.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_stage_track.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';
import 'package:multimax/main.dart';

import '../helpers/auth_fakes.dart';

// Made-up order: 108 of 822 are on a draft Delivery Note, nothing is packed.
class _Api extends FakeApiProvider {
  @override
  Future<Response> getPosUpload(String name) async => jsonResponse({
    'data': {
      'name': name,
      'customer': 'MADE-UP GENERAL TRADING L.L.C',
      'status': 'In Progress',
      'creation': '2026-12-24 14:08:00',
      'modified': '2026-12-24 14:08:00',
      'date': '2026-12-24',
      'items': [
        for (var i = 1; i <= 6; i++)
          {
            'name': 'p$i',
            'idx': i,
            'item_name': 'Wallet $i',
            'quantity': i == 6 ? 322 : 100,
            'stock_qty': i == 6 ? 322 : 100,
            'stock_uom': 'Nos',
            'uom': 'Nos',
            'conversion_factor': 1,
            'rate': 1,
          },
      ],
    },
  });
  @override
  Future<Response> callMethod(
    String method, {
    Map<String, dynamic>? params,
  }) async => jsonResponse({
    'message': method.contains('get_transitions')
        ? [
            {
              'action': 'Revert to Pending',
              'next_state': 'Pending',
              'custom_action_icon': 'undo',
            },
            {
              'action': 'Cancel',
              'next_state': 'Cancelled',
              'custom_action_icon': 'close',
            },
          ]
        : [],
    'docinfo': {},
  });
  @override
  Future<Response> hasDocPermission(String a, String b, String c) async =>
      jsonResponse({
        'message': {'has_permission': 1},
      });
  @override
  Future<Response> getDocTypeMeta(String doctype) async =>
      jsonResponse({'docs': []});
  @override
  Future<Response> getDeliveryNote(String name) async => jsonResponse({
    'data': {
      'name': 'DN-1',
      'docstatus': 0,
      'status': 'Draft',
      'is_return': 0,
      'po_no': 'KA-1',
      'posting_date': '2026-12-24',
      'modified': '2026-12-24 15:00:00',
      'items': [
        {
          'name': 'r1',
          'item_code': 'r1',
          'item_name': 'r1',
          'item_group': 'Wallets',
          'custom_invoice_serial_number': '1',
          'qty': 100,
          'uom': 'Nos',
          'stock_uom': 'Nos',
          'stock_qty': 100,
          'conversion_factor': 1,
          'packed_qty': 0,
        },
        {
          'name': 'r2',
          'item_code': 'r2',
          'item_name': 'r2',
          'item_group': 'Wallets',
          'custom_invoice_serial_number': '2',
          'qty': 8,
          'uom': 'Nos',
          'stock_uom': 'Nos',
          'stock_qty': 8,
          'conversion_factor': 1,
          'packed_qty': 0,
        },
      ],
    },
  });
  @override
  Future<Response> getDocumentList(
    String doctype, {
    int limit = 20,
    int limitStart = 0,
    List<String>? fields,
    String? groupBy = '',
    Map<String, dynamic>? filters,
    List<List<dynamic>>? filterTuples,
    Map<String, dynamic>? orFilters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) async => jsonResponse({
    'data': [
      if (doctype == 'Delivery Note' && filters?['docstatus'] == 0)
        {'name': 'DN-1'},
    ],
  });
}

class _Offline extends PosUploadFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('lib/assets/fonts/Inter-$w.ttf'));
    }
    // The real letters: whether a name fits depends on them.
    await inter.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() {
    Get.testMode = true;
    Get.put<ApiProvider>(_Api());
  });
  tearDown(Get.reset);

  const stages = [
    'Pending',
    'Delivery Note',
    'Packing',
    'To Deliver',
    'Out for Delivery',
    'Delivered',
    'Completed',
  ];

  Future<void> open(
    WidgetTester tester, {
    required Size size,
    double left = 0,
    double right = 0,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: 24, left: left, right: right);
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
    Get.lazyPut<PosUploadFormController>(_Offline.new);
    Get.toNamed<void>(
      '/pos',
      arguments: {'name': 'KA-2026-00001', 'mode': 'edit'},
    );
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, double offset) async {
    tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!
        .jumpTo(offset);
    await tester.pumpAndSettle();
  }

  Future<void> openDetails(WidgetTester tester) async {
    await scrollTo(tester, 900);
    await tester.tap(find.widgetWithText(Tab, 'Details'));
    await tester.pumpAndSettle();
  }

  Finder within(Type type, Finder finder) =>
      find.descendant(of: find.byType(type), matching: finder);

  /// Every stage is there in full: not cut, and no word broken in two.
  void expectNamed(WidgetTester tester, Type type) {
    for (final name in stages) {
      final text = within(type, find.text(name));
      expect(text, findsOneWidget, reason: name);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: name);
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(paragraph.getMinIntrinsicWidth(double.infinity)),
        reason: name,
      );
    }
  }

  for (final (name, size, right, scale, oneRow) in [
    ('a phone on its side', const Size(856, 384), 48.0, 1.0, true),
    ('a small phone on its side', const Size(640, 360), 48.0, 1.0, true),
    ('the narrowest wide screen', const Size(600, 960), 0.0, 1.0, true),
    ('a tablet on its side', const Size(1280, 800), 0.0, 1.0, true),
    ('a phone, large text', const Size(856, 384), 48.0, 2.0, false),
    ('the narrowest, large text', const Size(600, 960), 0.0, 2.0, false),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('all stages are named on $name, ${brightness.name}', (
        tester,
      ) async {
        await open(
          tester,
          size: size,
          right: right,
          textScale: scale,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        final track = find.byType(PosUploadStageTrack);
        expectNamed(tester, PosUploadStageTrack);
        for (final text in [
          '24 Dec 14:08',
          'In Progress · 13%',
          '108 of 822',
        ]) {
          expect(
            find.descendant(of: track, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        final tops = {
          for (final stage in stages)
            tester.getTopLeft(within(PosUploadStageTrack, find.text(stage))).dy,
        };
        expect(tops.length == 1, oneRow);

        await openDetails(tester);
        expect(tester.takeException(), isNull);
        expectNamed(tester, OrderProgressCard);
      });
    }
  }

  testWidgets('the pinned bar names the stages where they fit', (tester) async {
    await open(tester, size: const Size(856, 384), right: 48);
    await scrollTo(tester, 300);
    PosUploadPinned pinned() => tester
        .widget<PosUploadPinnedBar>(find.byType(PosUploadPinnedBar))
        .pinned;
    expect(pinned(), PosUploadPinned.track);
    expectNamed(tester, PosUploadPinnedBar);
    // In the middle of the strip, not against the header.
    final strip = tester.getTopLeft(find.byType(PosUploadPinnedBar)).dy;
    final bars = within(PosUploadPinnedBar, find.byType(ProgressBar));
    expect(tester.getTopLeft(bars.first).dy, greaterThan(strip + 3));
    await scrollTo(tester, 900);
    expect(pinned(), PosUploadPinned.action);
    expectNamed(tester, PosUploadPinnedBar);
    // The main action keeps its place.
    expect(
      within(PosUploadPinnedBar, find.text('Open Delivery Note')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (name, size, scale) in [
    ('a small tablet', const Size(600, 960), 1.0),
    ('large text', const Size(856, 384), 1.5),
  ]) {
    testWidgets('the pinned bar has bars alone: $name', (tester) async {
      await open(tester, size: size, textScale: scale);
      await scrollTo(tester, 900);
      expect(within(PosUploadPinnedBar, find.text('Packing')), findsNothing);
      expect(
        within(PosUploadPinnedBar, find.byType(ProgressBar)),
        findsNWidgets(7),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final (left, right) in [(0.0, 48.0), (48.0, 0.0), (32.0, 48.0)]) {
    testWidgets('nothing is under the sides, $left and $right', (tester) async {
      const width = 856.0;
      await open(
        tester,
        size: const Size(width, 384),
        left: left,
        right: right,
      );
      void expectClear() {
        final shown = find.byWidgetPredicate(
          (widget) =>
              widget is RichText ||
              widget is ProgressBar ||
              widget is ButtonStyleButton ||
              widget is TextField,
        );
        for (final element in shown.evaluate()) {
          final box = element.renderObject! as RenderBox;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          expect(rect.left, greaterThanOrEqualTo(left), reason: '$element');
          expect(
            rect.right,
            lessThanOrEqualTo(width - right + .01),
            reason: '$element',
          );
        }
      }

      expectClear();
      // The colours go on to the edges.
      for (final type in [DocTypeFormHeader, PosUploadStageTrack]) {
        final surface = type == DocTypeFormHeader
            ? within(type, find.byType(Material)).first
            : find.byType(type);
        expect(tester.getRect(surface).left, 0);
        expect(tester.getRect(surface).right, width);
      }
      for (final offset in [300.0, 900.0]) {
        await scrollTo(tester, offset);
        expectClear();
      }
      for (final tab in ['Packing', 'Details']) {
        await tester.tap(find.widgetWithText(Tab, tab));
        await tester.pumpAndSettle();
        expectClear();
      }
    });
  }

  testWidgets('turning the phone moves the header and the stages', (
    tester,
  ) async {
    await open(tester, size: const Size(384, 856));
    expect(
      within(PosUploadStageTrack, find.byType(OrderSteps)),
      findsOneWidget,
    );
    expect(find.byType(OrderStepper), findsNothing);
    final portraitHeader = tester.getRect(find.byTooltip('Share'));
    // The button's own margin.
    final margin = 384 - portraitHeader.right;

    tester.view.physicalSize = const Size(856, 384);
    tester.view.padding = const FakeViewPadding(top: 24, right: 48);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('Share')).right, 856 - 48 - margin);
    expectNamed(tester, PosUploadStageTrack);

    tester.view.physicalSize = const Size(384, 856);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('Share')), portraitHeader);
    await openDetails(tester);
    // Portrait keeps the bar and its rows, and no names in the pinned bar.
    expect(find.byType(OrderStepper), findsNothing);
    expect(within(PosUploadPinnedBar, find.text('Packing')), findsNothing);
  });

  testWidgets('another form keeps its header', (tester) async {
    tester.view.physicalSize = const Size(856, 384);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, right: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [DocTypeFormHeader(title: 'WO-1', onShare: () {})],
          ),
        ),
      ),
    );
    // Under the navigation bar, as before.
    expect(
      tester.getRect(find.byTooltip('Share')).right,
      greaterThan(856 - 48),
    );
  });
}
