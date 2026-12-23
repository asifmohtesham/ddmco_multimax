import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/item_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/scan_result_model.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_controller.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_item_form_controller.dart';

import '../support/delivery_note_fixture.dart';

// The picking limit of a POS Upload line, on the real item sheet. The fixture's
// batch and rack each hold 10, so a line for 6 is reached before the stock.

/// Every scan finds an item of [group].
class _FakeScan extends ScanService {
  String group = '';

  /// Answer with two items to choose from.
  bool several = false;

  @override
  Future<ScanResult> processScan(
    String barcode, {
    String? contextItemCode,
  }) async => several
      ? ScanResult(
          type: ScanType.multiple,
          rawCode: barcode,
          candidates: [_item(barcode), _item('OTHER')],
        )
      : ScanResult.item(rawCode: barcode, itemData: _item(barcode));

  Item _item(String code) => Item.fromJson({
    'name': code,
    'item_code': code,
    'item_name': 'Name of $code',
    'item_group': group,
  });
}

PosUpload _upload({double qty = 6}) => PosUpload.fromJson({
  'name': 'KA-2026-00001',
  'customer': 'Test Customer',
  'status': 'In Progress',
  'items': [
    for (final idx in [1, 2])
      {
        'idx': idx,
        'item_name': 'BELTS $idx',
        'uom': 'Doz',
        'conversion_factor': 12,
        'stock_uom': 'Nos',
        'stock_qty': qty,
      },
  ],
});

DeliveryNoteItem _row(
  String name,
  String group,
  double qty, {
  String serial = '1',
  String uom = 'Nos',
  double? factor,
}) => DeliveryNoteItem(
  name: name,
  itemCode: name,
  itemGroup: group,
  qty: qty,
  rate: 0,
  uom: uom,
  conversionFactor: factor,
  batchNo: 'BATCH-$name',
  warehouse: 'POS-Pick',
  rack: 'RACK-POS-PICK',
  customInvoiceSerialNumber: serial,
);

Future<DeliveryNoteFormController> _open(
  WidgetTester tester,
  List<DeliveryNoteItem> rows, {
  double lineQty = 6,
}) async {
  final note = await openNewDeliveryNote(tester);
  note.setWarehouse.value = 'POS-Pick';
  note.posUpload.value = _upload(qty: lineQty);
  note.items.addAll(rows);
  return note;
}

Future<DeliveryNoteItemFormController> _edit(
  WidgetTester tester,
  DeliveryNoteFormController note,
  DeliveryNoteItem row,
) async {
  unawaited(note.editItem(row));
  await tester.pumpAndSettle();
  return Get.find<DeliveryNoteItemFormController>();
}

/// Scans an item of [group] and fills in everything but the quantity.
Future<DeliveryNoteItemFormController> _scan(
  WidgetTester tester,
  DeliveryNoteFormController note,
  String group, {
  String serial = '1',
}) async {
  note.deliveryNote.value = note.deliveryNote.value!.copyWith(
    customer: 'Test Customer',
  );
  (Get.find<ScanService>() as _FakeScan).group = group;
  unawaited(note.scanBarcode('NEW-$group'));
  await tester.pumpAndSettle();
  final sheet = Get.find<DeliveryNoteItemFormController>();
  sheet.batchController.text = 'BATCH-NEW';
  await sheet.validateBatch('BATCH-NEW');
  sheet.rackController.text = 'RACK-POS-PICK';
  await sheet.validateRack('RACK-POS-PICK');
  await tester.pumpAndSettle();
  sheet.selectedSerial.value = serial;
  return sheet;
}

bool _accepts(DeliveryNoteItemFormController sheet, num qty) {
  sheet.qtyController.text = '$qty';
  sheet.validateSheet();
  return sheet.isSheetValid.value;
}

Future<void> _close(WidgetTester tester) async {
  Get.back<void>();
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() {
    registerDeliveryNoteTestServices();
    Get.replace<ScanService>(_FakeScan());
  });
  tearDown(Get.reset);

  group('editing goods', () {
    for (final parts in [2.0, 6.0]) {
      testWidgets('$parts buckles do not change the belts limit', (
        tester,
      ) async {
        final belts = _row('BELT', 'Belts', 6);
        final note = await _open(tester, [
          belts,
          _row('BUCKLE', 'Buckles', parts),
          _row('LOOP', 'Loops', parts),
          _row('TAG', 'Tags', parts),
        ]);
        final sheet = await _edit(tester, note, belts);

        expect(sheet.effectiveMaxQty, 6);
        expect(_accepts(sheet, 6), isTrue);
        expect(sheet.liveRemaining.value, 0);
        expect(sheet.serialDropdownItems.first.isFull, isFalse);
        expect(_accepts(sheet, 7), isFalse);
        expect(sheet.qtyError.value, 'Qty cannot exceed 6');
        await expectLater(sheet.submit(), throwsException);
        expect(note.items.first.qty, 6);
        await _close(tester);
      });
    }

    testWidgets('a line filled by other rows takes no more', (tester) async {
      final row = _row('BELT-A', 'Belts', 2);
      final note = await _open(tester, [row, _row('BELT-B', 'Belts', 6)]);
      final sheet = await _edit(tester, note, row);

      expect(_accepts(sheet, 3), isFalse);
      await expectLater(sheet.submit(), throwsException);
      expect(note.items.first.qty, 2);
      // What is already there may stay, for a new rack, or go down.
      expect(_accepts(sheet, 2), isTrue);
      expect(_accepts(sheet, 1), isTrue);
      // It may not move to another full line at its old quantity.
      note.items.add(_row('BELT-C', 'Belts', 6, serial: '2'));
      sheet.selectedSerial.value = '2';
      expect(sheet.effectiveMaxQty, 0);
      expect(sheet.isSheetValid.value, isFalse);
      await _close(tester);
    });

    testWidgets('several batches share one limit', (tester) async {
      final row = _row('BELT-A', 'Belts', 1);
      final note = await _open(tester, [
        row,
        _row('BELT-B', 'Belts', 2),
        _row('BELT-C', 'Belts', 1),
        _row('OTHER-LINE', 'Belts', 5, serial: '2'),
      ]);
      final sheet = await _edit(tester, note, row);
      expect(sheet.effectiveMaxQty, 3);
      await _close(tester);
    });

    testWidgets('a row in dozens is counted in the line unit', (tester) async {
      final row = _row('BELT-A', 'Belts', 1);
      final note = await _open(tester, [
        row,
        _row('BELT-B', 'Belts', 1, uom: 'Doz', factor: 12),
      ], lineQty: 15);
      final sheet = await _edit(tester, note, row);
      expect(sheet.effectiveMaxQty, 3);
      expect(note.dnQtyByLine[1], 13);
      await _close(tester);
    });

    testWidgets('stock still limits a line with room', (tester) async {
      final row = _row('BELT', 'Belts', 6);
      final note = await _open(tester, [row], lineQty: 50);
      final sheet = await _edit(tester, note, row);
      expect(sheet.effectiveMaxQty, 10);
      expect(_accepts(sheet, 11), isFalse);
      await _close(tester);
    });
  });

  group('scanning', () {
    testWidgets('goods fit beside a line full of buckles', (tester) async {
      final note = await _open(tester, [_row('BUCKLE', 'Buckles', 6)]);
      final sheet = await _scan(tester, note, 'Belts');

      expect(sheet.serialDropdownItems.first.isFull, isFalse);
      expect(_accepts(sheet, 7), isFalse);
      expect(_accepts(sheet, 6), isTrue);
      await sheet.submit();
      await tester.pumpAndSettle();
      expect(note.dnQtyByLine[1], 6);
      await _close(tester);
    });

    testWidgets('goods on a full line are refused until Allow Full', (
      tester,
    ) async {
      final note = await _open(tester, [_row('BELT', 'Belts', 6)]);
      final sheet = await _scan(tester, note, 'Belts');

      expect(sheet.serialDropdownItems.first.isFull, isTrue);
      expect(_accepts(sheet, 1), isFalse);
      expect(
        sheet.qtyError.value,
        'POS Upload line #1 is full. Switch on Allow Full to add more.',
      );
      await expectLater(sheet.submit(), throwsException);
      expect(note.items, hasLength(1));

      sheet.allowFullSerials.value = true;
      await tester.pump();
      expect(sheet.isSheetValid.value, isTrue);
      expect(sheet.effectiveMaxQty, 10);
      sheet.allowFullSerials.value = false;
      await tester.pump();
      expect(sheet.isSheetValid.value, isFalse);
      await _close(tester);
    });

    for (final group in ['Buckles', 'Loops', 'Tags']) {
      testWidgets('$group beside goods have the line quantity to themselves', (
        tester,
      ) async {
        final others = {'Buckles', 'Loops', 'Tags'}..remove(group);
        final note = await _open(tester, [
          _row('BELT', 'Belts', 6),
          for (final other in others) _row(other, other, 6),
        ]);
        final sheet = await _scan(tester, note, group);

        expect(sheet.serialDropdownItems.first.isFull, isFalse);
        expect(_accepts(sheet, 7), isFalse);
        expect(_accepts(sheet, 6), isTrue);
        await sheet.submit();
        await tester.pumpAndSettle();
        // The new row is known as a part before the note is saved.
        expect(note.items.last.itemGroup, group);
        expect(note.dnQtyByLine[1], 6);
        await _close(tester);
      });
    }

    testWidgets('a line with all its buckles takes more with Allow Full only', (
      tester,
    ) async {
      final note = await _open(tester, [
        _row('BELT', 'Belts', 2),
        _row('BUCKLE', 'Buckles', 6),
      ]);
      final sheet = await _scan(tester, note, 'Buckles');

      expect(sheet.serialDropdownItems.first.isFull, isTrue);
      expect(_accepts(sheet, 1), isFalse);
      expect(
        sheet.qtyError.value,
        'POS Upload line #1 has all its buckles. '
        'Switch on Allow Full to add more.',
      );
      await expectLater(sheet.submit(), throwsException);
      sheet.allowFullSerials.value = true;
      await tester.pump();
      expect(sheet.effectiveMaxQty, 10);
      await _close(tester);
    });

    testWidgets('parts scanned before the goods have the same limits', (
      tester,
    ) async {
      final note = await _open(tester, [
        _row('BUCKLE', 'Buckles', 4),
        _row('LOOP', 'Loops', 6),
      ]);
      final sheet = await _scan(tester, note, 'Buckles');

      expect(sheet.effectiveMaxQty, 2);
      expect(_accepts(sheet, 3), isFalse);
      expect(_accepts(sheet, 2), isTrue);
      await _close(tester);
    });
  });

  testWidgets('an item chosen from several keeps its group', (tester) async {
    final note = await _open(tester, [_row('BELT', 'Belts', 6)]);
    note.deliveryNote.value = note.deliveryNote.value!.copyWith(
      customer: 'Test Customer',
    );
    (Get.find<ScanService>() as _FakeScan)
      ..group = 'Buckles'
      ..several = true;
    unawaited(note.scanBarcode('MANY'));
    await tester.pumpAndSettle();
    // The list's rows have no Material of their own, which debug builds report.
    expect('${tester.takeException()}', isNot(contains('RenderFlex')));
    await tester.tap(find.text('Name of MANY'));
    await tester.pumpAndSettle();
    final sheet = Get.find<DeliveryNoteItemFormController>();
    expect(sheet.itemGroup.value, 'Buckles');
    expect(sheet.serialDropdownItems.first.isFull, isFalse);
    await _close(tester);
  });

  testWidgets('decimals use up a line exactly', (tester) async {
    final row = _row('BELT-A', 'Belts', 0.1);
    final note = await _open(tester, [
      row,
      _row('BELT-B', 'Belts', 0.1),
    ], lineQty: 0.3);
    final sheet = await _edit(tester, note, row);
    expect(_accepts(sheet, 0.2), isTrue);
    expect(_accepts(sheet, 0.21), isFalse);
    await _close(tester);
  });

  test('a rescan does not merge into a row in another unit', () {
    bool same(String a, String b) =>
        DeliveryNoteItemFormController.isDuplicateLine(
          _row('BELT', 'Belts', 1, uom: a),
          _row('BELT', 'Belts', 3, uom: b),
        );
    expect(same('Doz', 'Nos'), isFalse);
    expect(same('Nos', 'nos'), isTrue);
    expect(same('', 'Nos'), isTrue);
  });

  testWidgets('a rescan merges up to the limit, not past it', (tester) async {
    final note = await _open(tester, [
      DeliveryNoteItem(
        name: 'ROW',
        itemCode: 'NEW-Belts',
        itemGroup: 'Belts',
        qty: 4,
        rate: 0,
        uom: 'Nos',
        batchNo: 'BATCH-NEW',
        warehouse: 'POS-Pick',
        rack: 'RACK-POS-PICK',
        customInvoiceSerialNumber: '1',
      ),
    ]);
    final sheet = await _scan(tester, note, 'Belts');
    expect(_accepts(sheet, 3), isFalse);
    expect(_accepts(sheet, 2), isTrue);
    await sheet.submit();
    await tester.pumpAndSettle();
    expect(note.items.single.qty, 6);
    expect(note.completedCount, 1);
    await _close(tester);
  });

  testWidgets('editing a buckle is limited by the line', (tester) async {
    final buckle = _row('BUCKLE', 'Buckles', 2);
    final note = await _open(tester, [
      _row('BELT', 'Belts', 6),
      buckle,
      _row('BUCKLE-B', 'Buckles', 1),
    ]);
    final sheet = await _edit(tester, note, buckle);
    expect(sheet.effectiveMaxQty, 5);
    expect(_accepts(sheet, 5), isTrue);
    expect(_accepts(sheet, 6), isFalse);
    await _close(tester);
  });

  testWidgets('buckles already over the line may stay or go down', (
    tester,
  ) async {
    final buckle = _row('BUCKLE', 'Buckles', 8);
    final note = await _open(tester, [_row('BELT', 'Belts', 6), buckle]);
    final sheet = await _edit(tester, note, buckle);
    expect(_accepts(sheet, 8), isTrue);
    expect(_accepts(sheet, 7), isTrue);
    expect(_accepts(sheet, 9), isFalse);
    await _close(tester);
  });
}
