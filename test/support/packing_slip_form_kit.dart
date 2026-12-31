// The real Packing Slip form on a note with one row of 312 per invoice serial.
// The open slip is PS-1; the API holds the note's slips as the server does.
import 'dart:async';

import 'package:dio/dio.dart';
// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/item_model.dart';
import 'package:multimax/app/data/models/scan_result_model.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_binding.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_screen.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_item_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/main.dart';

import '../helpers/auth_fakes.dart';
import 'delivery_note_fixture.dart';

class FakeItemScan extends ScanService {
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

class OfflinePackingSlipForm extends PackingSlipFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

typedef SlipRow = ({
  String slip,
  String dnDetail,
  double qty,
  int docstatus,
});

SlipRow slipRow(String slip, String dnDetail, double qty, {int docstatus = 0}) =>
    (slip: slip, dnDetail: dnDetail, qty: qty, docstatus: docstatus);

/// Holds the note's slips as the server does.
class PackingSlipApi extends FakeDeliveryNoteApi {
  PackingSlipApi(this.rows, {int serials = 1, double submittedQty = 0}) {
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

  List<SlipRow> rows;

  /// The case number of each slip; without one it has the digits of its name.
  final caseNos = <String, int>{};

  /// What new slips were created from.
  final created = <Map<String, dynamic>>[];
  final saved = <String>[];

  /// Answers opening a slip, or saving one, with this status.
  int? openError;
  int? saveError;

  /// Holds the answer to a save back until completed.
  Completer<void>? saveGate;

  /// Holds a slip's document back until completed.
  Completer<void>? openGate;

  @override
  String get baseUrl => 'https://erp.example.com';

  /// The item a slip holds for a Delivery Note row, when not BELT.
  final codes = <String, String>{};

  /// The unit of what a slip holds; the server leaves it out.
  String? uom;

  /// The image of each Item; [imageReads] has the codes asked for.
  final images = <String, String>{};
  final imageReads = <List<String>>[];

  @override
  Future<Map<String, String>> getItemImages(List<String> itemCodes) async {
    imageReads.add(itemCodes);
    return {
      for (final code in itemCodes)
        if (images[code] case final image?) code: image,
    };
  }

  int caseNo(String slip) => caseNos[slip] ?? int.parse(slip.split('-').last);

  int docstatus(String slip) =>
      rows.where((row) => row.slip == slip).firstOrNull?.docstatus ?? 0;

  /// Answers every read of the slips' rows with this status.
  int? error;

  /// Holds the answer back until completed.
  Completer<void>? gate;

  /// As on the note's row; a row the note does not have, by its number.
  String _serial(String dnDetail) {
    for (final row in existingNote?['items'] as List? ?? const []) {
      if ((row as Map)['name'] == dnDetail) {
        return '${row['custom_invoice_serial_number']}';
      }
    }
    return dnDetail.split('-').last;
  }

  Map<String, dynamic> _slip(String name) => {
    'name': name,
    'delivery_note': 'DN-1',
    'customer': 'Test Customer',
    'docstatus': docstatus(name),
    'from_case_no': caseNo(name),
    'to_case_no': caseNo(name),
    'creation': '2026-12-28 10:00:00',
    'modified': '2026-12-28 10:00:00',
    'items': [
      for (final (i, row) in rows.indexed)
        if (row.slip == name)
          {
            'name': '$name-$i',
            'dn_detail': row.dnDetail,
            'item_code': codes[row.dnDetail] ?? 'BELT',
            'item_name': 'Name of ${codes[row.dnDetail] ?? 'BELT'}',
            'uom': uom,
            'qty': row.qty,
            'custom_invoice_serial_number': _serial(row.dnDetail),
          },
    ],
  };

  @override
  Future<Response> getDocument(String doctype, String name) async {
    if (doctype != 'Packing Slip') return super.getDocument(doctype, name);
    await openGate?.future;
    if (openError case final status?) throw httpError(status);
    return jsonResponse({'data': _slip(name)});
  }

  Future<Response> _save(String name, Map<String, dynamic> data) async {
    await saveGate?.future;
    if (saveError case final status?) throw httpError(status);
    saved.add(name);
    rows = [
      for (final row in rows)
        if (row.slip != name) row,
      for (final item in data['items'] as List)
        slipRow(name, item['dn_detail'] as String, item['qty'] as double),
    ];
    return jsonResponse({'data': _slip(name)});
  }

  @override
  Future<Response> createDocument(
    String doctype,
    Map<String, dynamic> data,
  ) async {
    created.add(data);
    // The first free name, as the naming series.
    var next = 1;
    while (rows.any((row) => row.slip == 'PS-$next')) {
      next++;
    }
    caseNos['PS-$next'] = data['from_case_no'] as int? ?? next;
    return _save('PS-$next', data);
  }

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
              'from_case_no': caseNo(row.slip),
              'to_case_no': caseNo(row.slip),
              if (withRows) ...{'dn_detail': row.dnDetail, 'qty': row.qty},
            },
      ],
    });
  }
}

Future<PackingSlipFormController> openPackingSlip(
  WidgetTester tester,
  PackingSlipApi api, {
  String mode = 'edit',
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Size size = const Size(800, 1400),
  PackingSlipLayout layout = PackingSlipLayout.combined,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  registerDeliveryNoteTestServices();
  await Get.find<StorageService>().savePackingSlipLayout('', layout.name);
  Get
    ..replace<ApiProvider>(api)
    ..replace<ScanService>(FakeItemScan());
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
  Get.lazyPut<PackingSlipFormController>(OfflinePackingSlipForm.new);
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
  await settle(tester);
  return Get.find<PackingSlipFormController>();
}

/// `pumpAndSettle` never ends while a spinner turns.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

PackingSlipItemFormController get itemSheet =>
    Get.find<PackingSlipItemFormController>();

/// The line under the serial, on a POS Upload line of 312.
String usedLine(int used, int pending) =>
    'Qty: 312  •  Used: $used  •  Pending: $pending';

bool acceptsQty(num qty) {
  itemSheet.qtyController.text = '$qty';
  itemSheet.validateSheet();
  return itemSheet.isSheetValid.value;
}

void tapRow(PackingSlipFormController form, [int index = 0]) =>
    form.prepareSheetForAdd(form.linkedDeliveryNote.value!.items[index]);

Future<void> closeSheet(WidgetTester tester) async {
  if (Get.find<PackingSlipFormController>().isItemSheetOpen.value) {
    Get.back<void>();
  }
  await settle(tester);
  await tester.pump(const Duration(seconds: 10)); // the snackbar goes
  await settle(tester);
}
