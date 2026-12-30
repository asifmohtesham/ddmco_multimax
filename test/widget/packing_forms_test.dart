import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/main.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_binding.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_controller.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_screen.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_binding.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_screen.dart';
import 'package:multimax/app/shared/pos_upload/packing_widgets.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';

import '../helpers/auth_fakes.dart';
import '../support/delivery_note_fixture.dart';

// Made-up records: line 1 is packed in case 1, line 2 is being packed.
Map<String, dynamic> _upload(String name) => {
  'name': name,
  'status': 'Pending',
  'modified': '2026-12-01 10:00:00',
  'items': [
    for (final (idx, item, qty) in [(1, 'Wallet', 24), (2, 'Belt', 240)])
      {
        'name': 'pos-$idx',
        'idx': idx,
        'item_name': item,
        'quantity': qty,
        'stock_qty': qty,
        'stock_uom': 'Nos',
        'uom': 'Nos',
        'conversion_factor': 1,
        'rate': 1,
      },
  ],
};

Map<String, dynamic> _note({int docstatus = 0, int isReturn = 0}) => {
  'name': 'DN-1',
  'docstatus': docstatus,
  'status': docstatus == 1 ? 'To Bill' : 'Draft',
  'is_return': isReturn,
  'po_no': 'KA-1',
  'posting_date': '2026-12-01',
  'modified': '2026-12-01 10:00:00',
  'items': [
    for (final (row, serial, group, qty, packed) in [
      ('row-1', '1', 'Wallets', 24, 24),
      ('row-2', '2', 'Belts', 240, 0),
      ('row-b', '2', 'Buckles', 240, 0),
    ])
      {
        'name': row,
        'item_code': row,
        'item_name': row,
        'item_group': group,
        'custom_invoice_serial_number': serial,
        'qty': qty,
        'uom': 'Nos',
        'stock_uom': 'Nos',
        'stock_qty': qty,
        'conversion_factor': 1,
        'packed_qty': packed,
      },
  ],
};

Map<String, dynamic> _slip(
  String name,
  int docstatus,
  int caseNo,
  String dnDetail,
  double qty,
) => {
  'name': name,
  'docstatus': docstatus,
  'creation': '2026-12-01 11:00:00',
  'from_case_no': caseNo,
  'to_case_no': caseNo,
  'dn_detail': dnDetail,
  'qty': qty,
  'item_code': dnDetail,
  'item_name': dnDetail,
  'idx': 1,
};

List<Map<String, dynamic>> _slips() => [
  _slip('PS-1', 1, 1, 'row-1', 24),
  _slip('PS-2', 0, 2, 'row-2', 120),
];

/// What the Packing card says of [_slips].
void _expectSummary([
  List<String> says = const [
    '120 in draft',
    '24 of 264 packed',
    '120 not started',
    '2 Cases',
  ],
]) {
  final card = find.byType(PackingSummaryBanner);
  Finder inCard(Finder text) => find.descendant(of: card, matching: text);
  for (final text in says) {
    expect(inCard(find.text(text)), findsOneWidget, reason: text);
  }
  // And nothing else of the kind.
  final figures = inCard(
    find.textContaining(
      RegExp(r'^\d.* (in draft|packed|not started|Cases?)$|^Over DN Qty$'),
    ),
  );
  expect(figures, findsNWidgets(says.length));
}

/// What the Order Progress card says.
void _expectProgress(List<String> says) {
  final card = find.byType(OrderProgressCard);
  for (final text in says) {
    expect(
      find.descendant(of: card, matching: find.text(text, findRichText: true)),
      findsOneWidget,
      reason: text,
    );
  }
}

/// The caption of a line's bar.
Finder _caption(String name, String figures) => find.byWidgetPredicate(
  (widget) =>
      widget is BarCaption && widget.name == name && widget.figures == figures,
);

/// The two bars of each line of [_note] and [_slips], and its cases.
void _expectLines() {
  for (final (name, figures) in [
    ('Delivery Note', '24 of 24 · 100%'),
    ('Packing Slips', '24 of 24 · 100%'),
    ('Delivery Note', '240 of 240 · 100%'),
    ('Packing Slips', '120 of 240 · 50%'),
  ]) {
    expect(_caption(name, figures), findsOneWidget, reason: '$name $figures');
  }
  for (final text in ['✓ Case #1', 'Case #2']) {
    expect(find.text(text), findsOneWidget, reason: text);
  }
}

class _PosApi extends FakeApiProvider {
  String upload = 'KA-1';
  String? status;

  /// The Stock Entry of an MX- order; null without one.
  int? stockEntry;
  bool hasNote = true;

  /// Holds the history back until it completes.
  Completer<void>? docinfoGate;
  Map<String, dynamic>? stockEntryFilters;
  Map<String, dynamic> docinfo = {};
  Map<String, dynamic> note = _note();
  List<Map<String, dynamic>>? slips = _slips();
  bool slipsBroken = false;
  int slipReads = 0;

  @override
  Future<Response> getPosUpload(String name) async => jsonResponse({
    'data': {..._upload(upload), if (status != null) 'status': status},
  });

  @override
  Future<Response> callMethod(
    String method, {
    Map<String, dynamic>? params,
  }) async {
    if (method.endsWith('get_docinfo')) await docinfoGate?.future;
    return jsonResponse({'message': [], 'docinfo': docinfo});
  }

  @override
  Future<Response> hasDocPermission(
    String doctype,
    String name,
    String ptype,
  ) async => jsonResponse({
    'message': {'has_permission': 1},
  });

  @override
  Future<Response> getDocTypeMeta(String doctype) async =>
      jsonResponse({'docs': []});

  @override
  Future<Response> getDeliveryNote(String name) async =>
      jsonResponse({'data': note});

  @override
  Future<Response> getStockEntry(String name) async => jsonResponse({
    'data': {'name': name, 'docstatus': stockEntry, 'items': <dynamic>[]},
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
  }) async {
    if (doctype == 'Delivery Note') {
      return jsonResponse({
        'data': [
          if (hasNote && filters?['docstatus'] == note['docstatus'])
            {'name': 'DN-1'},
        ],
      });
    }
    if (doctype == 'Stock Entry') {
      stockEntryFilters = filters;
      return jsonResponse({
        'data': [
          if (stockEntry != null) {'name': 'SE-1'},
        ],
      });
    }
    if (doctype == 'Packing Slip') {
      slipReads++;
      if (slipsBroken) throw httpError(500);
      if (slips == null) throw httpError(403);
      return jsonResponse({'data': slips});
    }
    return jsonResponse({'data': []});
  }
}

class _OfflinePosForm extends PosUploadFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

class _OfflineNoteForm extends DeliveryNoteFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  Future<void> open(
    WidgetTester tester,
    String route,
    Map<String, dynamic> arguments, {
    Brightness brightness = Brightness.light,
    Size size = const Size(400, 1400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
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
            binding: PosUploadFormBinding(),
            page: () => const PosUploadFormScreen(),
          ),
          GetPage(
            name: '/note',
            binding: DeliveryNoteFormBinding(),
            page: () => const DeliveryNoteFormScreen(),
          ),
          GetPage(
            name: AppRoutes.PACKING_SLIP,
            page: () => Scaffold(body: Text('Slips ${Get.arguments}')),
          ),
        ],
      ),
    );
    if (route == '/pos') {
      Get.lazyPut<PosUploadFormController>(_OfflinePosForm.new);
    } else {
      Get.lazyPut<DeliveryNoteFormController>(_OfflineNoteForm.new);
    }
    Get.toNamed<void>(route, arguments: arguments);
    await tester.pumpAndSettle();
  }

  group('POS Upload form', () {
    late _PosApi api;
    setUp(() => Get.put<ApiProvider>(api = _PosApi()));

    Future<void> openForm(
      WidgetTester tester, {
      Brightness brightness = Brightness.light,
      Size size = const Size(400, 1400),
      double textScale = 1,
    }) => open(
      tester,
      '/pos',
      {'name': api.upload, 'mode': 'edit'},
      brightness: brightness,
      size: size,
      textScale: textScale,
    );

    Future<void> openTab(WidgetTester tester, String label) async {
      await tester.tap(find.widgetWithText(Tab, label));
      await tester.pumpAndSettle();
    }

    Future<void> tapLine(WidgetTester tester, String item) async {
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    for (final brightness in Brightness.values) {
      testWidgets('summary and lines, ${brightness.name}', (tester) async {
        await openForm(tester, brightness: brightness);
        // The order of the POS Upload, with DN, Draft and Packed.
        final belt = find.ancestor(
          of: find.text('Belt'),
          matching: find.byKey(const ValueKey(2)),
        );
        for (final text in ['2', '240', '120']) {
          expect(
            find.descendant(of: belt, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        expect(
          tester.getTopLeft(find.text('Wallet')).dy,
          lessThan(tester.getTopLeft(find.text('Belt')).dy),
        );
        expect(find.bySemanticsLabel(RegExp('All packed')), findsOneWidget);
        expect(
          find.text(
            'DN Qty 264 · Draft Packed Qty 120 · Packed Qty 24 · 2 Cases',
          ),
          findsOneWidget,
        );

        // One line is open at a time.
        await tapLine(tester, 'Wallet');
        for (final (name, figures) in [
          ('Delivery Note', '24 of 24 · 100%'),
          ('Packing Slips', '24 of 24 · 100%'),
        ]) {
          expect(
            _caption(name, figures),
            findsOneWidget,
            reason: '$name $figures',
          );
        }
        for (final text in ['✓ Case #1']) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        await tapLine(tester, 'Belt');
        for (final (name, figures) in [
          ('Delivery Note', '240 of 240 · 100%'),
          ('Packing Slips', '120 of 240 · 50%'),
        ]) {
          expect(
            _caption(name, figures),
            findsOneWidget,
            reason: '$name $figures',
          );
        }
        for (final text in ['Case #2']) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        expect(find.byType(LineProgressBars), findsOneWidget);
        expect(find.textContaining('Matched'), findsNothing);

        await openTab(tester, 'Packing');
        _expectSummary();
        expect(api.slipReads, 1, reason: 'one request for all slips');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a narrow screen with large text', (tester) async {
      api.status = 'In Progress';
      await openForm(tester, size: const Size(320, 900), textScale: 1.6);
      expect(tester.takeException(), isNull);
      // The figures go under the name.
      final belt = find.text('Belt', skipOffstage: false);
      await tester.scrollUntilVisible(
        belt,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(belt);
      await tester.pumpAndSettle();
      await tapLine(tester, 'Belt');
      expect(find.text('Draft '), findsWidgets);
      expect(tester.takeException(), isNull);
      for (final tab in ['Packing', 'Details']) {
        await openTab(tester, tab);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('follows a slip that is submitted', (tester) async {
      await openForm(tester);
      await openTab(tester, 'Packing');
      api.slips = [
        _slip('PS-1', 1, 1, 'row-1', 24),
        _slip('PS-2', 1, 2, 'row-2', 240),
      ];
      PackingSlipProvider.notifyChanged('DN-1');
      await tester.pumpAndSettle();
      _expectSummary(['264 of 264 packed', '2 Cases']);
      expect(api.slipReads, 2);
    });

    testWidgets('without access to slips: packed_qty and no error', (
      tester,
    ) async {
      api.slips = null;
      await openForm(tester);
      await openTab(tester, 'Packing');
      _expectSummary(['24 of 264 packed', '240 not packed']);
      expect(find.textContaining('could not be read'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('Case '), findsNothing);
    });

    testWidgets('a failed read says so', (tester) async {
      api.slipsBroken = true;
      await openForm(tester);
      await openTab(tester, 'Packing');
      expect(find.textContaining('could not be read'), findsOneWidget);
    });

    testWidgets('a note without slips says it once', (tester) async {
      api.slips = [];
      await openForm(tester);
      await openTab(tester, 'Packing');
      expect(
        find.descendant(
          of: find.byType(PackingSummaryBanner),
          matching: find.text('No Packing Slips'),
        ),
        findsOneWidget,
      );
      await openTab(tester, 'Items 2');
      await tapLine(tester, 'Belt');
      expect(_caption('Packing Slips', '0 of 240 · 0%'), findsOneWidget);
    });

    testWidgets('lines not on the Delivery Note fold into one row', (
      tester,
    ) async {
      api.note = _note()..['items'] = [(_note()['items'] as List).first];
      api.slips = [_slip('PS-1', 1, 1, 'row-1', 24)];
      await openForm(tester);
      expect(find.text('On Delivery Note 1'), findsOneWidget);
      expect(find.text('Not on Delivery Note 1'), findsOneWidget);
      expect(find.text('All 2'), findsOneWidget);
      expect(find.text('Wallet'), findsOneWidget);
      expect(find.text('Belt'), findsNothing);
      expect(find.text('1 line'), findsOneWidget);
      expect(find.text('End of list'), findsOneWidget);
      expect(
        find.text('DN Qty 24 · Draft Packed Qty 0 · Packed Qty 24 · 1 Case'),
        findsOneWidget,
      );

      await tester.tap(find.text('Not on the Delivery Note'));
      await tester.pumpAndSettle();
      expect(find.text('Belt'), findsOneWidget);
      expect(find.text('Wallet'), findsNothing);

      // A reload keeps the choice.
      await Get.find<PosUploadFormController>().fetchPosUpload();
      await tester.pumpAndSettle();
      expect(find.text('Belt'), findsOneWidget);
      expect(find.text('Wallet'), findsNothing);

      // A search looks through every line.
      await tester.enterText(find.byType(TextField), 'wal');
      await tester.pumpAndSettle();
      expect(find.text('Wallet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a Stock Entry upload has no packing', (tester) async {
      api.upload = 'MX-1';
      await openForm(tester);
      expect(find.widgetWithText(Tab, 'Packing'), findsNothing);
      expect(api.slipReads, 0);
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('2 lines'), findsOneWidget);
      await openTab(tester, 'Details');
      expect(find.byType(PackingSummaryBanner), findsNothing);
      expect(find.text('Stock Entry'), findsWidgets);
      _expectProgress(['Step 1 of 3']);
    });

    testWidgets('an order that a Stock Entry delivers', (tester) async {
      api
        ..upload = 'MX-1'
        ..status = 'In Progress'
        ..stockEntry = 0;
      await openForm(tester);
      await openTab(tester, 'Details');
      _expectProgress(['Step 2 of 3', 'In Progress\nDraft', 'Next: Completed']);
      // A cancelled entry, or one for another purpose, is not the order's.
      expect(api.stockEntryFilters?['docstatus'], ['<', 2]);
      expect(api.stockEntryFilters?['purpose'], 'Material Issue');
      expect(tester.takeException(), isNull);
    });

    testWidgets('an order without a Delivery Note', (tester) async {
      api
        ..hasNote = false
        ..status = 'In Progress';
      await openForm(tester);
      await openTab(tester, 'Details');
      _expectProgress([
        'In Progress · 0%\nNo Delivery Note',
        'Next: create the Delivery Note',
      ]);

      api.status = 'To Deliver';
      await Get.find<PosUploadFormController>().fetchPosUpload();
      await tester.pumpAndSettle();
      _expectProgress([
        'This order is To Deliver, but it has no submitted Delivery Note.',
      ]);
    });

    testWidgets('a history that is still loading is not "Not recorded"', (
      tester,
    ) async {
      api
        ..status = 'Out for Delivery'
        ..note = _note(docstatus: 1);
      await openForm(tester);
      await openTab(tester, 'Details');
      api
        ..status = 'Delivered'
        ..docinfoGate = Completer<void>();
      final reload = Get.find<PosUploadFormController>().fetchPosUpload();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      _expectProgress(['Step 6 of 7', 'Loading…']);
      api.docinfoGate!.complete();
      await reload;
      await tester.pumpAndSettle();
      _expectProgress(['Not recorded']);
    });

    testWidgets('how far the order is', (tester) async {
      api.status = 'In Progress';
      await openForm(tester);
      await openTab(tester, 'Details');
      _expectProgress([
        'Step 3 of 7',
        'In Progress · 100%\n264 of 264',
        'Draft · 55%\n144 of 264 · 24 submitted · 9% · 2 cases',
        'Next: finish packing',
      ]);

      // Submitting the note and the slips moves it on after a reload.
      api
        ..status = 'Completed'
        ..note = _note(docstatus: 1)
        ..slips = [
          _slip('PS-1', 1, 1, 'row-1', 24),
          _slip('PS-2', 1, 2, 'row-2', 240),
        ]
        ..docinfo = {
          'versions': [
            {
              'creation': '2026-12-03 10:00:00',
              'data':
                  '{"changed": [["status", "To Deliver", "Delivered"]], '
                  '"updater_reference": {"pos_delivery": {"action": "Pick up"}}}',
            },
          ],
        };
      await Get.find<PosUploadFormController>().fetchPosUpload();
      await tester.pumpAndSettle();
      _expectProgress([
        'Step 7 of 7',
        'Submitted\n264 of 264',
        'Submitted · 100%\n264 of 264 · 2 cases',
        'Picked up',
        '3 Dec 10:00',
      ]);
      expect(find.textContaining('Next:'), findsNothing);
    });

    testWidgets('the card does not guess while the note is unknown', (
      tester,
    ) async {
      api.status = 'In Progress';
      await openForm(tester);
      expect(find.text('Finish packing'), findsOneWidget);

      final form = Get.find<PosUploadFormController>();
      form.isLoadingLinked.value = true;
      await tester.pump();
      expect(find.text('Loading…'), findsOneWidget);
      expect(find.text('Finish packing'), findsNothing);
      form.isLoadingLinked.value = false;

      api
        ..status = 'Pending'
        ..note = (_note()..['items'] = [(_note()['items'] as List)[1]])
        ..slips = null;
      await form.fetchPosUpload();
      await tester.pumpAndSettle();
      expect(find.text('Loading…'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tap on a case lists its lines', (tester) async {
      await openForm(tester);
      await openTab(tester, 'Packing');
      await tester.tap(find.text('Case 2'));
      await tester.pumpAndSettle();
      expect(find.text('Belt'), findsOneWidget);
      expect(find.text('Wallet'), findsNothing);

      await tester.tap(find.byTooltip('Show all cases'));
      await tester.pumpAndSettle();
      expect(find.text('Wallet'), findsOneWidget);
    });
  });

  group('Delivery Note form', () {
    late FakeDeliveryNoteApi api;
    setUp(() {
      api = registerDeliveryNoteTestServices()
        ..existingNote = _note()
        ..posUpload = _upload('KA-1')
        ..slipRows = _slips();
    });

    Future<void> openForm(
      WidgetTester tester, {
      Brightness brightness = Brightness.light,
      Size size = const Size(400, 1400),
      double textScale = 1,
    }) async {
      // The Details tab opens first, and its rows are too wide for a phone in
      // the test font, so the screen is narrowed on the Items tab.
      await open(
        tester,
        '/note',
        {'name': 'DN-1', 'mode': 'view'},
        brightness: brightness,
        size: const Size(1000, 1400),
      );
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      await tester.pumpAndSettle();
    }

    for (final brightness in Brightness.values) {
      testWidgets('summary and lines, ${brightness.name}', (tester) async {
        await openForm(tester, brightness: brightness);
        _expectSummary();
        _expectProgress([
          'Step 1 of 7',
          'Draft · 100%\n264 of 264',
          'Next: Delivery Note',
        ]);
        _expectLines();
        expect(find.text('Packed Qty'), findsNothing);
        // The percentage of the old header and its status are gone.
        expect(find.text('Completed'), findsNothing);
        // DN Qty leaves the buckles out: 240, not 480.
        expect(find.text('480 Nos'), findsNothing);
        expect(api.slipReads, 1);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a filter without lines keeps the overview', (tester) async {
      await openForm(tester);
      Get.find<DeliveryNoteFormController>().setFilter('Pending');
      await tester.pumpAndSettle();
      expect(find.text('No items match the filter.'), findsOneWidget);
      expect(find.byType(OrderProgressCard), findsOneWidget);
      _expectSummary();
    });

    testWidgets('a delivered order: times and the pick up from its history', (
      tester,
    ) async {
      api
        ..existingNote = _note(docstatus: 1)
        ..posUpload = {..._upload('KA-1'), 'status': 'Delivered'}
        ..docinfo = {
          'versions': [
            {
              'creation': '2026-12-03 10:00:00',
              'data': '{"changed": [["status", "To Deliver", "Delivered"]]}',
            },
          ],
        };
      await openForm(tester);
      _expectProgress(['Step 6 of 7', 'Picked up', '3 Dec 10:00']);
    });

    testWidgets('an unsaved note has no slips, and no failure', (tester) async {
      await open(tester, '/note', {
        'name': '',
        'mode': 'new',
        'posUploadName': 'KA-1',
      }, size: const Size(1000, 1400));
      // Without a warehouse the form asks for one instead of the items.
      Get.find<DeliveryNoteFormController>().setWarehouse.value = 'WH-Pick';
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
      _expectProgress(['Draft · 0%', '0 of 264', 'No Packing Slips']);
      expect(find.textContaining('could not be read'), findsNothing);
      expect(find.text('Missing'), findsNWidgets(2));
      expect(api.slipReads, 0);
    });

    testWidgets('a cancelled note shows no order progress', (tester) async {
      api.existingNote = _note(docstatus: 2);
      await openForm(tester);
      expect(find.byType(OrderProgressCard), findsNothing);
    });

    testWidgets('a narrow screen with large text', (tester) async {
      await openForm(tester, size: const Size(320, 1000), textScale: 1.6);
      expect(tester.takeException(), isNull);
    });

    const mismatch = 'Straps 240, buckles 200. They must match before packing.';
    Map<String, dynamic> strapsNote({int docstatus = 0, int buckles = 200}) {
      final note = _note(docstatus: docstatus);
      final rows = note['items'] as List;
      (rows[1] as Map)['item_group'] = 'Straps';
      (rows[2] as Map)['qty'] = buckles;
      (rows[2] as Map)['stock_qty'] = buckles;
      return note;
    }

    for (final brightness in Brightness.values) {
      testWidgets('warns when straps and buckles differ, ${brightness.name}', (
        tester,
      ) async {
        api.existingNote = strapsNote();
        await openForm(
          tester,
          brightness: brightness,
          size: const Size(320, 2400),
          textScale: 1.6,
        );
        expect(find.text(mismatch), findsOneWidget);
        final dark = brightness == Brightness.dark;
        expect(
          tester.widget<Text>(find.text(mismatch)).style?.color,
          dark ? AppColors.orange300 : AppColors.orange700,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('warns about straps without buckles until they are added', (
      tester,
    ) async {
      const missing =
          'Straps 240, no buckles. Add the same quantity of buckles.';
      final full = strapsNote(buckles: 240);
      api.existingNote = {
        ...full,
        'items': [
          for (final row in full['items'] as List)
            if ((row as Map)['item_group'] != 'Buckles') row,
        ],
      };
      await openForm(tester, size: const Size(320, 2400), textScale: 1.6);
      expect(find.text(missing), findsOneWidget);
      expect(find.text('Check Buckles'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final form = Get.find<DeliveryNoteFormController>();
      final note = form.deliveryNote.value!;
      final completed = form.completedCount;
      final pending = form.pendingCount;
      expect(completed + pending, form.allCount);
      expect(form.completedLines, isNot(contains(2)));

      // The line is listed under Pending, not under Completed.
      form.setFilter('Completed');
      await tester.pumpAndSettle();
      expect(find.text('Check Buckles'), findsNothing);
      form.setFilter('Pending');
      await tester.pumpAndSettle();
      expect(find.text('Check Buckles'), findsOneWidget);
      form.setFilter('All');
      await tester.pumpAndSettle();
      final straps = note.items.firstWhere((row) => row.itemGroup == 'Straps');
      form.deliveryNote.value = note.copyWith(
        items: [
          ...note.items,
          straps.copyWith(name: 'DNI-B', itemGroup: 'Buckles'),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text(missing), findsNothing);
      expect(find.text('Check Buckles'), findsNothing);
      expect(form.completedLines, contains(2));
      expect(form.completedCount, completed + 1);
      expect(form.pendingCount, pending - 1);
    });

    testWidgets('a submitted note names the open line too', (tester) async {
      api.existingNote = strapsNote(docstatus: 1);
      await openForm(tester);
      expect(find.text('Check Buckles'), findsOneWidget);
      expect(find.text(mismatch), findsNothing);
    });

    testWidgets('the warning follows an edit of the note', (tester) async {
      api.existingNote = strapsNote();
      await openForm(tester);
      expect(find.text(mismatch), findsOneWidget);
      final form = Get.find<DeliveryNoteFormController>();
      final note = form.deliveryNote.value!;
      form.deliveryNote.value = note.copyWith(
        items: [
          for (final row in note.items)
            row.itemGroup == 'Buckles' ? row.copyWith(qty: 240) : row,
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text(mismatch), findsNothing);
    });

    for (final (name, note) in [
      ('when they match', strapsNote(buckles: 240)),
      ('on a submitted note', strapsNote(docstatus: 1)),
    ]) {
      testWidgets('no warning $name', (tester) async {
        api.existingNote = note;
        await openForm(tester);
        expect(
          find.byWidgetPredicate(
            (widget) => widget is BarCaption && widget.name == 'Delivery Note',
          ),
          findsNWidgets(2),
        );
        expect(find.textContaining('must match'), findsNothing);
      });
    }

    testWidgets("a tap on a case opens the note's slips", (tester) async {
      await openForm(tester);
      await tester.tap(find.text('✓ Case #1'));
      await tester.pumpAndSettle();
      expect(
        find.text('Slips {filters: {delivery_note: DN-1}}'),
        findsOneWidget,
      );
    });

    testWidgets('pull to refresh reads the slips again', (tester) async {
      await openForm(tester);
      api.slipRows = [_slip('PS-1', 1, 1, 'row-1', 24)];
      await tester.fling(find.text('✓ Case #1'), const Offset(0, 600), 1500);
      await tester.pumpAndSettle();
      _expectSummary(['24 of 264 packed', '240 not started', '1 Case']);
    });

    testWidgets('without access to slips: packed_qty and no error', (
      tester,
    ) async {
      api.slipRows = null;
      await openForm(tester);
      _expectSummary(['24 of 264 packed', '240 not packed']);
      expect(find.textContaining('Case #'), findsNothing);
      expect(
        _caption('Submitted Packing Slips', '24 of 24 · 100%'),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('draft slips of a submitted note are not counted', (
      tester,
    ) async {
      api.existingNote = _note(docstatus: 1);
      await openForm(tester);
      _expectSummary(['24 of 264 packed', '240 not started', '1 Case']);
      expect(_caption('Packing Slips', '0 of 240 · 0%'), findsOneWidget);
      expect(find.text('Case #2'), findsNothing);
    });

    testWidgets('a return shows no packing and asks for none', (tester) async {
      api.existingNote = _note(docstatus: 1, isReturn: 1);
      await openForm(tester);
      expect(find.byType(PackingSummaryBanner), findsNothing);
      expect(find.byType(OrderProgressCard), findsNothing);
      expect(find.byType(LineProgressBars), findsNothing);
      expect(api.slipReads, 0);
    });
  });
}
