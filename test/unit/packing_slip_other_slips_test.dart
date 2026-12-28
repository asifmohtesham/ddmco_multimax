import 'dart:async';

import 'package:dio/dio.dart';
// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/item_model.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/scan_result_model.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_binding.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_screen.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_item_form_controller.dart';
import 'package:multimax/main.dart';

import '../helpers/auth_fakes.dart';
import '../support/delivery_note_fixture.dart';

// What the note's other Packing Slips hold counts as packed. The real form runs
// on a note with one row of 312 per invoice serial; this slip is PS-1.

class _FakeScan extends ScanService {
  @override
  Future<ScanResult> processScan(
    String barcode, {
    String? contextItemCode,
  }) async => ScanResult.item(
    rawCode: barcode,
    itemData: Item.fromJson({
      'name': barcode,
      'item_code': barcode,
      'item_name': 'Name of $barcode',
      'item_group': 'Belts',
    }),
  );
}

class _OfflineForm extends PackingSlipFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

typedef _Row = ({String slip, String dnDetail, double qty, int docstatus});

_Row _row(String slip, String dnDetail, double qty, {int docstatus = 0}) =>
    (slip: slip, dnDetail: dnDetail, qty: qty, docstatus: docstatus);

/// Holds the note's slips as the server does.
class _Api extends FakeDeliveryNoteApi {
  _Api(this.rows, {int serials = 1, double submittedQty = 0}) {
    existingNote = {
      'name': 'DN-1',
      'customer': 'Test Customer',
      'docstatus': 0,
      'items': [
        for (var i = 1; i <= serials; i++)
          {
            'name': 'row-$i',
            'item_code': 'BELT',
            'item_name': 'Name of BELT',
            'item_group': 'Belts',
            'qty': 312,
            'packed_qty': i == 1 ? submittedQty : 0,
            'uom': 'Nos',
            'custom_invoice_serial_number': '$i',
          },
      ],
    };
  }

  List<_Row> rows;

  /// Answers every read of the slips' rows with this status.
  int? error;

  /// Holds the answer back until completed.
  Completer<void>? gate;

  Map<String, dynamic> _slip(String name) => {
    'name': name,
    'delivery_note': 'DN-1',
    'customer': 'Test Customer',
    'docstatus': 0,
    'from_case_no': 1,
    'to_case_no': 1,
    'creation': '2026-12-28 10:00:00',
    'modified': '2026-12-28 10:00:00',
    'items': [
      for (final (i, row) in rows.indexed)
        if (row.slip == name)
          {
            'name': '$name-$i',
            'dn_detail': row.dnDetail,
            'item_code': 'BELT',
            'item_name': 'Name of BELT',
            'qty': row.qty,
            'custom_invoice_serial_number': row.dnDetail.split('-').last,
          },
    ],
  };

  @override
  Future<Response> getDocument(String doctype, String name) async =>
      doctype == 'Packing Slip'
      ? jsonResponse({'data': _slip(name)})
      : super.getDocument(doctype, name);

  Response _save(String name, Map<String, dynamic> data) {
    rows = [
      for (final row in rows)
        if (row.slip != name) row,
      for (final item in data['items'] as List)
        _row(name, item['dn_detail'] as String, item['qty'] as double),
    ];
    return jsonResponse({'data': _slip(name)});
  }

  @override
  Future<Response> createDocument(
    String doctype,
    Map<String, dynamic> data,
  ) async => _save('PS-1', data);

  @override
  Future<Response> updateDocument(
    String doctype,
    String name,
    Map<String, dynamic> data,
  ) async => _save(name, data);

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
    expect(doctype, 'Packing Slip');
    slipReads++;
    await gate?.future;
    if (error case final status?) throw httpError(status);
    final active = '${filters?['docstatus']}' == '[<, 2]';
    // As frappe: the rows come only when their fields are asked for.
    final withRows = fields?.contains('items.dn_detail') ?? false;
    return jsonResponse({
      'data': [
        for (final row in rows)
          if (!active || row.docstatus < 2)
            {
              'name': row.slip,
              'docstatus': row.docstatus,
              if (withRows) ...{'dn_detail': row.dnDetail, 'qty': row.qty},
            },
      ],
    });
  }
}

Future<PackingSlipFormController> _open(
  WidgetTester tester,
  _Api api, {
  String mode = 'edit',
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  // The test font is wide: the green "linked" line needs the room.
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  registerDeliveryNoteTestServices();
  Get
    ..replace<ApiProvider>(api)
    ..replace<ScanService>(_FakeScan());
  await tester.pumpWidget(
    GetMaterialApp(
      theme: buildAppTheme(AppScheme.of(brightness), brightness),
      home: const SizedBox.shrink(),
      getPages: [
        GetPage(
          name: '/slip',
          binding: PackingSlipFormBinding(),
          page: () => const PackingSlipFormScreen(),
        ),
      ],
    ),
  );
  Get.lazyPut<PackingSlipFormController>(_OfflineForm.new);
  unawaited(
    Get.toNamed<void>(
      '/slip',
      arguments: {
        'name': mode == 'new' ? '' : 'PS-1',
        'mode': mode,
        'deliveryNote': 'DN-1',
      },
    ),
  );
  await _settle(tester);
  await tester.tap(find.text('Items'));
  await _settle(tester);
  return Get.find<PackingSlipFormController>();
}

/// `pumpAndSettle` never ends while a spinner turns.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

PackingSlipItemFormController get _sheet =>
    Get.find<PackingSlipItemFormController>();

/// The line under the serial, on a POS Upload line of 312.
String _used(int used, int pending) =>
    'Qty: 312  •  Used: $used  •  Pending: $pending';

bool _accepts(num qty) {
  _sheet.qtyController.text = '$qty';
  _sheet.validateSheet();
  return _sheet.isSheetValid.value;
}

void _tapRow(PackingSlipFormController form, [int index = 0]) =>
    form.prepareSheetForAdd(form.linkedDeliveryNote.value!.items[index]);

Future<void> _close(WidgetTester tester) async {
  if (Get.find<PackingSlipFormController>().isItemSheetOpen.value) {
    Get.back<void>();
  }
  await _settle(tester);
  await tester.pump(const Duration(seconds: 10)); // the snackbar goes
  await _settle(tester);
}

void main() {
  tearDown(Get.reset);

  testWidgets('two slips of 156 fill a row of 312', (tester) async {
    final form = await _open(
      tester,
      _Api([_row('PS-1', 'row-1', 156), _row('PS-2', 'row-1', 156)]),
    );
    final row = form.linkedDeliveryNote.value!.items.single;

    expect(form.getPackedQtyForDnItem('row-1'), 312);
    expect(form.getGlobalPackedQty('1'), 312);
    expect((form.pendingCount, form.completedCount), (0, 1));
    form.toggleInvoiceExpand('1');
    await _settle(tester);
    expect(find.text('312 / 312'), findsOneWidget);

    await form.scanBarcode('BELT');
    await tester.pump();
    expect(form.isItemSheetOpen.value, isFalse);
    expect(
      find.textContaining(
        'all 312 are already packed, 156 of them in other Packing Slips',
      ),
      findsOneWidget,
    );
    _tapRow(form);
    expect(form.isItemSheetOpen.value, isFalse);
    expect(row.qty, 312);

    // This slip's own 156 may change, but not grow.
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await _settle(tester);
    expect(_sheet.qtyInfoText, 'Remaining: 156.00');
    expect(_accepts(157), isFalse);
    expect(_accepts(155), isTrue);
    await _close(tester);
  });

  testWidgets('a row other slips fill alone says so', (tester) async {
    final form = await _open(
      tester,
      _Api([
        _row('PS-2', 'row-1', 156),
        _row('PS-3', 'row-1', 156, docstatus: 1),
      ]),
    );
    _tapRow(form);
    await tester.pump();
    expect(form.isItemSheetOpen.value, isFalse);
    expect(
      find.textContaining('all 312 are already packed in other Packing Slips'),
      findsOneWidget,
    );
    await _close(tester);
  });

  testWidgets('a row partly packed by other slips leaves the rest', (
    tester,
  ) async {
    final form = await _open(
      tester,
      _Api([
        _row('PS-2', 'row-1', 100),
        _row('PS-3', 'row-1', 12, docstatus: 1),
        _row('PS-4', 'row-1', 200, docstatus: 2),
      ]),
    );
    expect(form.getPackedQtyForDnItem('row-1'), 112, reason: 'not cancelled');
    _tapRow(form);
    await _settle(tester);
    expect(_sheet.qtyInfoText, 'Remaining: 200.00');
    expect(_sheet.qtyController.text, '200');
    expect(_accepts(201), isFalse);
    expect(_accepts(200), isTrue);
    await _close(tester);
  });

  testWidgets('a scan moves past a row that another slip fills', (
    tester,
  ) async {
    final form = await _open(
      tester,
      _Api([
        _row('PS-2', 'row-1', 312),
        _row('PS-2', 'row-2', 12),
      ], serials: 2),
    );
    unawaited(form.scanBarcode('BELT'));
    await _settle(tester);
    expect(form.currentItemDnDetail, 'row-2');
    expect(_sheet.qtyInfoText, 'Remaining: 300.00');
    expect(
      [for (final o in form.serialOptionsForSheet()) o.remaining],
      [0, 300],
    );
    expect(_sheet.sumQtyUsedForSerial('2'), 12);
    await _close(tester);
  });

  testWidgets('belts packed do not use up the buckles of their line', (
    tester,
  ) async {
    final api = _Api([
      _row('PS-1', 'row-1', 156),
      _row('PS-2', 'row-1', 156),
      _row('PS-2', 'row-2', 12),
    ], serials: 2);
    final rows = api.existingNote!['items'] as List;
    (rows[1] as Map)
      ..['item_code'] = 'BUCKLE'
      ..['item_group'] = 'Buckles'
      ..['custom_invoice_serial_number'] = '1';
    final form = await _open(tester, api);
    form.posUpload.value = PosUpload.fromJson({
      'name': 'KA-1',
      'items': [
        {'idx': 1, 'item_name': 'Belt', 'quantity': 312},
      ],
    });
    await _settle(tester);

    _tapRow(form, 1);
    await _settle(tester);
    expect(_sheet.qtyController.text, '300');
    expect(find.text(_used(312, 0)), findsOneWidget);
    expect(_accepts(100), isTrue);
    await tester.pump();
    expect(find.text(_used(112, 200)), findsOneWidget);
    // The label follows a quantity that is refused.
    expect(_accepts(301), isFalse);
    await tester.pump();
    expect(find.text(_used(313, -1)), findsOneWidget);
    await _close(tester);

    // The belts: this slip's own 156 beside the other slip's.
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await _settle(tester);
    expect(find.text(_used(312, 0)), findsOneWidget);
    expect(_accepts(100), isTrue);
    await tester.pump();
    expect(find.text(_used(256, 56)), findsOneWidget);
    await _close(tester);
  });

  testWidgets('an unchanged row shows what is still pending', (tester) async {
    final form = await _open(tester, _Api([_row('PS-1', 'row-1', 100)]));
    form.posUpload.value = PosUpload.fromJson({
      'name': 'KA-1',
      'items': [
        {'idx': 1, 'item_name': 'Belt', 'quantity': 312},
      ],
    });
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await _settle(tester);
    expect(find.text(_used(100, 212)), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a new slip is not counted twice once it is saved', (
    tester,
  ) async {
    final api = _Api([_row('PS-2', 'row-1', 100)]);
    final form = await _open(tester, api, mode: 'new');
    _tapRow(form);
    await _settle(tester);
    _sheet.qtyController.text = '50';
    final reads = api.slipReads;
    // Another person packs 12 meanwhile.
    api.rows = [...api.rows, _row('PS-3', 'row-1', 12)];
    unawaited(form.addItem());
    await _settle(tester);
    await _close(tester);

    expect(form.packingSlip.value!.name, 'PS-1');
    expect(api.slipReads, reads + 1, reason: 'a save reads the rows again');
    expect(form.getPackedQtyForDnItem('row-1'), 162);

    final before = api.slipReads;
    await form.reloadDocument();
    await _close(tester);
    expect(api.slipReads, greaterThan(before));
    expect(form.getPackedQtyForDnItem('row-1'), 162);

    // An edit that is not saved yet replaces what the server holds.
    form.packingSlip.value = form.packingSlip.value!.copyWith(
      items: <PackingSlipItem>[],
    );
    expect(form.getPackedQtyForDnItem('row-1'), 112);
  });

  testWidgets('a tap waits for the other slips, then counts them', (
    tester,
  ) async {
    final api = _Api([_row('PS-2', 'row-1', 156)])..gate = Completer();
    final form = await _open(tester, api);
    expect(find.textContaining('Checking'), findsOneWidget);
    _tapRow(form);
    unawaited(form.scanBarcode('BELT'));
    await _settle(tester);
    expect(form.isItemSheetOpen.value, isFalse);

    api.gate!.complete();
    await _settle(tester);
    expect(find.textContaining('Checking'), findsNothing);
    expect(_sheet.qtyInfoText, 'Remaining: 156.00');
    await _close(tester);
  });

  testWidgets('a slow answer does not stop packing, and still counts', (
    tester,
  ) async {
    final api = _Api([_row('PS-2', 'row-1', 156)])..gate = Completer();
    final form = await _open(tester, api);
    _tapRow(form);
    await tester.pump(const Duration(seconds: 8));
    await _settle(tester);
    expect(_sheet.qtyInfoText, 'Remaining: up to 312.00');
    expect(_accepts(312), isTrue);

    api.gate!.complete();
    await _settle(tester);
    expect(_sheet.qtyInfoText, 'Remaining: 156.00');
    expect(_sheet.isSheetValid.value, isFalse);
    expect(_sheet.qtyError.value, 'Qty cannot exceed 156');
    // Nor does a save that was already on its way go through.
    await form.addItem();
    expect(form.packingSlip.value!.items, isEmpty);
    await _close(tester);
  });

  for (final (status, says, retry) in [
    (403, 'You may not read', false),
    (500, 'could not be read', true),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('answer $status is told, ${brightness.name}', (tester) async {
        final api = _Api([_row('PS-2', 'row-1', 156)], submittedQty: 100)
          ..error = status;
        final form = await _open(
          tester,
          api,
          brightness: brightness,
          textScale: 1.3,
        );
        expect(find.textContaining(says), findsOneWidget);
        expect(find.text('Retry'), retry ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull);

        // What the Delivery Note itself knows, its submitted slips, counts.
        expect(form.getPackedQtyForDnItem('row-1'), 100);
        _tapRow(form);
        await _settle(tester);
        expect(
          _sheet.qtyInfoText,
          'Remaining: up to 212.00',
        );
        await _close(tester);

        if (!retry) return;
        api.error = null;
        await tester.tap(find.text('Retry'));
        await _settle(tester);
        expect(find.textContaining(says), findsNothing);
        expect(form.getPackedQtyForDnItem('row-1'), 156);
      });
    }
  }

  testWidgets('a failed refresh keeps the last figures and says so', (
    tester,
  ) async {
    final api = _Api([_row('PS-2', 'row-1', 156)]);
    final form = await _open(tester, api);
    api.error = 500;
    PackingSlipProvider.notifyChanged('DN-1');
    await _settle(tester);
    expect(form.getPackedQtyForDnItem('row-1'), 156);
    expect(find.textContaining('may be out of date'), findsOneWidget);

    api.error = null;
    await tester.tap(find.text('Retry'));
    await _settle(tester);
    expect(find.textContaining('may be out of date'), findsNothing);
  });

  testWidgets('figures on screen follow a refresh', (tester) async {
    final api = _Api([_row('PS-2', 'row-1', 156)]);
    final form = await _open(tester, api);
    form.toggleInvoiceExpand('1');
    await _settle(tester);
    expect(find.text('156 / 312'), findsOneWidget);
    expect(find.textContaining('156'), findsNWidgets(2));

    api.rows = [_row('PS-2', 'row-1', 200)];
    PackingSlipProvider.notifyChanged('DN-1');
    await _settle(tester);
    expect(find.text('200 / 312'), findsOneWidget);
    expect(find.textContaining('156'), findsNothing);
  });
}
