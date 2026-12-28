import 'dart:async';

// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/item_model.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/models/scan_result_model.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_binding.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_item_form_controller.dart';

import '../support/delivery_note_fixture.dart';

// A Delivery Note row with nothing left to pack takes nothing more. The real
// form and item sheet run on a note with one row of 6 per invoice serial.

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

PackingSlipItem _packed(String name, String dnDetail, double qty) =>
    PackingSlipItem.fromJson({
      'name': name,
      'dn_detail': dnDetail,
      'item_code': 'BELT',
      'item_name': 'Name of BELT',
      'qty': qty,
      'custom_invoice_serial_number': dnDetail.split('-').last,
    });

Future<PackingSlipFormController> _open(
  WidgetTester tester,
  List<PackingSlipItem> packed, {
  int serials = 1,
  List<Map<String, dynamic>> otherSlips = const [],
}) async {
  final api = registerDeliveryNoteTestServices()..slipRows = otherSlips;
  Get.replace<ScanService>(_FakeScan());
  api.existingNote = {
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
          'qty': 6,
          'uom': 'Nos',
          'custom_invoice_serial_number': '$i',
        },
    ],
  };
  await tester.pumpWidget(
    GetMaterialApp(
      home: const SizedBox.shrink(),
      getPages: [
        GetPage(
          name: '/slip',
          binding: PackingSlipFormBinding(),
          page: () => const Scaffold(body: SizedBox.shrink()),
        ),
      ],
    ),
  );
  unawaited(
    Get.toNamed(
      '/slip',
      arguments: {'name': '', 'mode': 'new', 'deliveryNote': 'DN-1'},
    ),
  );
  await tester.pumpAndSettle();
  final form = Get.find<PackingSlipFormController>();
  await tester.pump();
  expect(form.linkedDeliveryNote.value?.items, hasLength(serials));
  form.packingSlip.value = form.packingSlip.value!.copyWith(items: packed);
  return form;
}

bool _accepts(PackingSlipItemFormController sheet, num qty) {
  sheet.qtyController.text = '$qty';
  sheet.validateSheet();
  return sheet.isSheetValid.value;
}

Future<void> _close(WidgetTester tester) async {
  if (Get.find<PackingSlipFormController>().isItemSheetOpen.value) {
    Get.back<void>();
  }
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(Get.reset);

  testWidgets('scanning a fully packed item opens no sheet and says why', (
    tester,
  ) async {
    final form = await _open(tester, [_packed('a', 'row-1', 6)]);
    await form.scanBarcode('BELT');
    await tester.pump();

    expect(form.isItemSheetOpen.value, isFalse);
    expect(form.shakeTrigger.value, 1);
    expect(find.textContaining('all 6 are already packed'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('tapping a row that another slip has packed opens no sheet', (
    tester,
  ) async {
    final form = await _open(
      tester,
      [],
      otherSlips: [
        {'name': 'OTHER', 'docstatus': 0, 'dn_detail': 'row-1', 'qty': 6},
      ],
    );
    form.prepareSheetForAdd(form.linkedDeliveryNote.value!.items.first);
    await tester.pump();

    expect(form.isItemSheetOpen.value, isFalse);
    await _close(tester);
  });

  testWidgets('a scan still moves on to the serial with room', (tester) async {
    final form = await _open(tester, [
      _packed('a', 'row-1', 6),
      _packed('b', 'row-2', 2),
    ], serials: 2);
    unawaited(form.scanBarcode('BELT'));
    await tester.pumpAndSettle();
    final sheet = Get.find<PackingSlipItemFormController>();

    expect(form.currentItemDnDetail, 'row-2');
    expect(sheet.qtyInfoText, 'Remaining: 4.00');
    expect(_accepts(sheet, 4), isTrue);
    expect(sheet.qtyError.value, isEmpty);
    expect(_accepts(sheet, 5), isFalse);
    expect(sheet.qtyError.value, 'Qty cannot exceed 4');

    // The dropdown disables a full serial; reaching one must not lift the cap.
    sheet.selectedSerial.value = '1';
    expect(form.currentItemDnDetail, 'row-1');
    expect(_accepts(sheet, 1), isFalse);
    sheet.adjustQty(5);
    expect(sheet.qtyController.text, '0');
    await _close(tester);
  });

  testWidgets('editing a fully packed row leaves out its own quantity', (
    tester,
  ) async {
    final row = _packed('a', 'row-1', 6);
    final form = await _open(tester, [row]);
    unawaited(form.editItem(row));
    await tester.pumpAndSettle();
    final sheet = Get.find<PackingSlipItemFormController>();

    expect(sheet.qtyInfoText, 'Remaining: 6.00');
    expect(_accepts(sheet, 5), isTrue);
    expect(_accepts(sheet, 7), isFalse);

    // Without a linked Delivery Note row there is no limit.
    form.bsMaxQty.value = null;
    expect(sheet.qtyInfoText, isEmpty);
    expect(_accepts(sheet, 7), isTrue);
    expect(sheet.qtyError.value, isEmpty);
    await _close(tester);
  });

  testWidgets('editing a row whose line other rows fill takes nothing', (
    tester,
  ) async {
    final row = _packed('b', 'row-1', 2);
    final form = await _open(tester, [_packed('a', 'row-1', 6), row]);
    unawaited(form.editItem(row));
    await tester.pumpAndSettle();
    final sheet = Get.find<PackingSlipItemFormController>();

    expect(sheet.qtyInfoText, 'Remaining: 0.00');
    expect(_accepts(sheet, 100), isFalse);
    expect(sheet.qtyError.value, contains('Nothing left to pack'));
    await _close(tester);
  });
}
