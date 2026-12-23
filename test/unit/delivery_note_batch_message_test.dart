import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/item_model.dart';
import 'package:multimax/app/data/models/scan_result_model.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_item_form_controller.dart';

import '../support/delivery_note_fixture.dart';

// "Batch has no available stock" is said only of a batch that was looked up and
// is empty, never before one is chosen.

const _noStock = 'Batch has no available stock (balance: 0)';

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

/// The Add Item sheet after scanning an item, with no batch yet.
Future<DeliveryNoteItemFormController> _openSheet(WidgetTester tester) async {
  final note = await openNewDeliveryNote(tester);
  note.setWarehouse.value = 'POS-Pick';
  note.deliveryNote.value = note.deliveryNote.value!.copyWith(
    customer: 'Test Customer',
  );
  unawaited(note.scanBarcode('BELT'));
  await tester.pumpAndSettle();
  return Get.find<DeliveryNoteItemFormController>();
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

  testWidgets('no batch chosen: no message, and the row cannot be added', (
    tester,
  ) async {
    final sheet = await _openSheet(tester);
    for (final qty in ['', '5']) {
      sheet.qtyController.text = qty;
      sheet.validateSheet();
      await tester.pumpAndSettle();
      expect(sheet.qtyError.value, '');
      expect(find.text(_noStock), findsNothing);
      expect(sheet.isQtyValid.value, isFalse);
      expect(sheet.isSheetValid.value, isFalse);
    }
    await _close(tester);
  });

  testWidgets('no message while the batch is being looked up', (tester) async {
    final sheet = await _openSheet(tester);
    sheet.batchController.text = 'BATCH-NEW';
    final lookup = sheet.validateBatch('BATCH-NEW');
    sheet.validateSheet();
    expect(sheet.isValidatingBatch.value, isTrue);
    expect(sheet.qtyError.value, '');
    expect(sheet.isSheetValid.value, isFalse);
    await lookup;
    await _close(tester);
  });

  testWidgets('an unknown batch is reported on the batch field only', (
    tester,
  ) async {
    final sheet = await _openSheet(tester);
    sheet.batchController.text = 'BATCH-UNKNOWN';
    await sheet.validateBatch('BATCH-UNKNOWN');
    expect(sheet.batchError.value, contains('not found'));
    expect(sheet.qtyError.value, '');
    expect(sheet.isSheetValid.value, isFalse);
    await _close(tester);
  });

  testWidgets('an empty batch still says so, until it is cleared', (
    tester,
  ) async {
    final sheet = await _openSheet(tester);
    sheet.batchController.text = 'BATCH-EMPTY';
    await sheet.validateBatch('BATCH-EMPTY');
    await tester.pumpAndSettle();
    expect(sheet.qtyError.value, _noStock);
    expect(find.text(_noStock), findsOneWidget);
    expect(sheet.isSheetValid.value, isFalse);

    sheet.batchController.clear();
    sheet.resetBatch();
    sheet.validateSheet();
    expect(sheet.qtyError.value, '');
    await _close(tester);
  });
}
