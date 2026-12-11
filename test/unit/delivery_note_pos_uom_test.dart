import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_item_form_controller.dart';
import 'package:multimax/app/modules/delivery_note/form/so_pick.dart';

import '../support/delivery_note_fixture.dart';

/// A POS Upload whose line 1 is counted in Nos and priced per Doz.
PosUpload _upload() => PosUpload.fromJson({
      'name': 'KA-2026-00001',
      'customer': 'Test Customer',
      'status': 'In Progress',
      'items': [
        {
          'idx': 1,
          'item_name': 'WALLETS',
          'qty': 5,
          'rate_uom': 'Doz',
          'rate': 60,
          'conversion_factor': 12,
          'stock_uom': 'Nos',
          'stock_qty': 60,
          'amount': 300,
        },
      ],
    });

DeliveryNoteItem _savedRow(String uom) => DeliveryNoteItem(
      name: 'DN-ROW-1',
      itemCode: 'ITEM-1',
      qty: 1,
      rate: 0,
      uom: uom,
      batchNo: 'BATCH-1',
      warehouse: 'POS-Pick',
      rack: 'RACK-POS-PICK',
      customInvoiceSerialNumber: '1',
    );

const _reason = 'POS Upload line #1 is in Nos, but this row is in Doz. '
    'The units must match.';

void main() {
  late FakeDeliveryNoteApi api;

  setUp(() => api = registerDeliveryNoteTestServices());
  tearDown(Get.reset);

  testWidgets('a row must be in its POS Upload line stock unit', (
    tester,
  ) async {
    final controller = await openNewDeliveryNote(tester);
    controller.posUpload.value = _upload();

    expect(controller.uomMismatchReason('1', 'Doz'), _reason);
    expect(controller.uomMismatchReason('1', 'Nos'), isNull);
    expect(controller.uomMismatchReason('1', 'nos'), isNull);
    // No such line, or no serial: nothing to compare with.
    expect(controller.uomMismatchReason('9', 'Doz'), isNull);
    expect(controller.uomMismatchReason(null, 'Doz'), isNull);
  });

  testWidgets('the item sheet refuses a saved row in another unit', (
    tester,
  ) async {
    final controller = await openNewDeliveryNote(tester);
    controller.setWarehouse.value = 'POS-Pick';
    controller.posUpload.value = _upload();
    final row = _savedRow('Doz');
    controller.items.add(row);
    unawaited(controller.editItem(row));
    await tester.pumpAndSettle();
    final child = Get.find<DeliveryNoteItemFormController>();
    expect(child.isSheetValid.value, isTrue);

    await expectLater(
      child.submit(),
      throwsA(
        isA<Exception>().having((e) => '$e', 'message', contains(_reason)),
      ),
    );
    expect(identical(controller.items.single, row), isTrue);
    expect(api.creates, isEmpty);

    Get.back<void>();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('voucher assignment refuses a row in another unit', (
    tester,
  ) async {
    final controller = await openNewDeliveryNote(tester);
    controller.salesOrder.value = const SoPickContext(
      name: 'SO-1',
      customer: 'Test Customer',
      poNo: 'KA-2026-00001',
      lines: [],
    );
    expect(controller.orderUploadName, 'KA-2026-00001');
    controller.posUpload.value = _upload();
    final row = _savedRow('Doz');
    controller.items.add(row);

    expect(
      await controller.applyVoucherAssignment({0: 1}),
      'Row 1: $_reason',
    );
    expect(identical(controller.items.single, row), isTrue);
    expect(controller.deliveryNote.value?.poNo, isNot('KA-2026-00001'));
    expect(api.creates, isEmpty);
  });
}
