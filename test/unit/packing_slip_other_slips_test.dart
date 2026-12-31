import 'dart:async';

// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';

import '../support/packing_slip_form_kit.dart';

// What the note's other Packing Slips hold counts as packed. The real form runs
// on a note with one row of 312 per invoice serial; this slip is PS-1.

void main() {
  tearDown(Get.reset);

  testWidgets('two slips of 156 fill a row of 312', (tester) async {
    final form = await openPackingSlip(
      tester,
      PackingSlipApi([slipRow('PS-1', 'row-1', 156), slipRow('PS-2', 'row-1', 156)]),
    );
    final row = form.linkedDeliveryNote.value!.items.single;

    expect(form.getPackedQtyForDnItem('row-1'), 312);
    expect(form.getGlobalPackedQty('1'), 312);
    expect((form.pendingCount, form.completedCount), (0, 1));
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
    tapRow(form);
    expect(form.isItemSheetOpen.value, isFalse);
    expect(row.qty, 312);

    // This slip's own 156 may change, but not grow.
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await settle(tester);
    expect(itemSheet.qtyInfoText, 'Remaining: 156.00');
    expect(acceptsQty(157), isFalse);
    expect(acceptsQty(155), isTrue);
    await closeSheet(tester);
  });

  testWidgets('a row other slips fill alone says so', (tester) async {
    final form = await openPackingSlip(
      tester,
      PackingSlipApi([
        slipRow('PS-2', 'row-1', 156),
        slipRow('PS-3', 'row-1', 156, docstatus: 1),
      ]),
    );
    tapRow(form);
    await tester.pump();
    expect(form.isItemSheetOpen.value, isFalse);
    expect(
      find.textContaining('all 312 are already packed in other Packing Slips'),
      findsOneWidget,
    );
    await closeSheet(tester);
  });

  testWidgets('a row partly packed by other slips leaves the rest', (
    tester,
  ) async {
    final form = await openPackingSlip(
      tester,
      PackingSlipApi([
        slipRow('PS-2', 'row-1', 100),
        slipRow('PS-3', 'row-1', 12, docstatus: 1),
        slipRow('PS-4', 'row-1', 200, docstatus: 2),
      ]),
    );
    expect(form.getPackedQtyForDnItem('row-1'), 112, reason: 'not cancelled');
    tapRow(form);
    await settle(tester);
    expect(itemSheet.qtyInfoText, 'Remaining: 200.00');
    expect(itemSheet.qtyController.text, '200');
    expect(acceptsQty(201), isFalse);
    expect(acceptsQty(200), isTrue);
    await closeSheet(tester);
  });

  testWidgets('a scan moves past a row that another slip fills', (
    tester,
  ) async {
    final form = await openPackingSlip(
      tester,
      PackingSlipApi([
        slipRow('PS-2', 'row-1', 312),
        slipRow('PS-2', 'row-2', 12),
      ], serials: 2),
    );
    unawaited(form.scanBarcode('BELT'));
    await settle(tester);
    expect(form.currentItemDnDetail, 'row-2');
    expect(itemSheet.qtyInfoText, 'Remaining: 300.00');
    expect(
      [for (final o in form.serialOptionsForSheet()) o.remaining],
      [0, 300],
    );
    expect(itemSheet.sumQtyUsedForSerial('2'), 12);
    await closeSheet(tester);
  });

  testWidgets('belts packed do not use up the buckles of their line', (
    tester,
  ) async {
    final api = PackingSlipApi([
      slipRow('PS-1', 'row-1', 156),
      slipRow('PS-2', 'row-1', 156),
      slipRow('PS-2', 'row-2', 12),
    ], serials: 2);
    final rows = api.existingNote!['items'] as List;
    (rows[1] as Map)
      ..['item_code'] = 'BUCKLE'
      ..['item_group'] = 'Buckles'
      ..['custom_invoice_serial_number'] = '1';
    final form = await openPackingSlip(tester, api);
    form.posUpload.value = PosUpload.fromJson({
      'name': 'KA-1',
      'items': [
        {'idx': 1, 'item_name': 'Belt', 'quantity': 312},
      ],
    });
    await settle(tester);

    tapRow(form, 1);
    await settle(tester);
    expect(itemSheet.qtyController.text, '300');
    expect(find.text(usedLine(312, 0)), findsOneWidget);
    expect(acceptsQty(100), isTrue);
    await tester.pump();
    expect(find.text(usedLine(112, 200)), findsOneWidget);
    // The label follows a quantity that is refused.
    expect(acceptsQty(301), isFalse);
    await tester.pump();
    expect(find.text(usedLine(313, -1)), findsOneWidget);
    await closeSheet(tester);

    // The belts: this slip's own 156 beside the other slip's.
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await settle(tester);
    expect(find.text(usedLine(312, 0)), findsOneWidget);
    expect(acceptsQty(100), isTrue);
    await tester.pump();
    expect(find.text(usedLine(256, 56)), findsOneWidget);
    await closeSheet(tester);
  });

  testWidgets('an unchanged row shows what is still pending', (tester) async {
    final form = await openPackingSlip(tester, PackingSlipApi([slipRow('PS-1', 'row-1', 100)]));
    form.posUpload.value = PosUpload.fromJson({
      'name': 'KA-1',
      'items': [
        {'idx': 1, 'item_name': 'Belt', 'quantity': 312},
      ],
    });
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await settle(tester);
    expect(find.text(usedLine(100, 212)), findsOneWidget);
    await closeSheet(tester);
  });

  testWidgets('a new slip is not counted twice once it is saved', (
    tester,
  ) async {
    final api = PackingSlipApi([slipRow('PS-2', 'row-1', 100)]);
    final form = await openPackingSlip(tester, api, mode: 'new');
    tapRow(form);
    await settle(tester);
    itemSheet.qtyController.text = '50';
    final reads = api.slipReads;
    // Another person packs 12 meanwhile.
    api.rows = [...api.rows, slipRow('PS-3', 'row-1', 12)];
    unawaited(form.addItem());
    await settle(tester);
    await closeSheet(tester);

    expect(form.packingSlip.value!.name, 'PS-1');
    expect(api.slipReads, reads + 1, reason: 'a save reads the rows again');
    expect(form.getPackedQtyForDnItem('row-1'), 162);

    final before = api.slipReads;
    await form.reloadDocument();
    await closeSheet(tester);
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
    final api = PackingSlipApi([slipRow('PS-2', 'row-1', 156)])..gate = Completer();
    final form = await openPackingSlip(tester, api);
    expect(find.textContaining('Checking'), findsOneWidget);
    tapRow(form);
    unawaited(form.scanBarcode('BELT'));
    await settle(tester);
    expect(form.isItemSheetOpen.value, isFalse);

    api.gate!.complete();
    await settle(tester);
    expect(find.textContaining('Checking'), findsNothing);
    expect(itemSheet.qtyInfoText, 'Remaining: 156.00');
    await closeSheet(tester);
  });

  testWidgets('a slow answer does not stop packing, and still counts', (
    tester,
  ) async {
    final api = PackingSlipApi([slipRow('PS-2', 'row-1', 156)])..gate = Completer();
    final form = await openPackingSlip(tester, api);
    tapRow(form);
    await tester.pump(const Duration(seconds: 8));
    await settle(tester);
    expect(itemSheet.qtyInfoText, 'Remaining: up to 312.00');
    expect(acceptsQty(312), isTrue);

    api.gate!.complete();
    await settle(tester);
    expect(itemSheet.qtyInfoText, 'Remaining: 156.00');
    expect(itemSheet.isSheetValid.value, isFalse);
    expect(itemSheet.qtyError.value, 'Qty cannot exceed 156');
    // Nor does a save that was already on its way go through.
    await form.addItem();
    expect(form.packingSlip.value!.items, isEmpty);
    await closeSheet(tester);
  });

  for (final (status, says, retry) in [
    (403, 'You may not read', false),
    (500, 'could not be read', true),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('answer $status is told, ${brightness.name}', (tester) async {
        final api = PackingSlipApi([slipRow('PS-2', 'row-1', 156)], submittedQty: 100)
          ..error = status;
        final form = await openPackingSlip(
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
        tapRow(form);
        await settle(tester);
        expect(
          itemSheet.qtyInfoText,
          'Remaining: up to 212.00',
        );
        await closeSheet(tester);

        if (!retry) return;
        api.error = null;
        await tester.tap(find.text('Retry'));
        await settle(tester);
        expect(find.textContaining(says), findsNothing);
        expect(form.getPackedQtyForDnItem('row-1'), 156);
      });
    }
  }

  testWidgets('a failed refresh keeps the last figures and says so', (
    tester,
  ) async {
    final api = PackingSlipApi([slipRow('PS-2', 'row-1', 156)]);
    final form = await openPackingSlip(tester, api);
    api.error = 500;
    PackingSlipProvider.notifyChanged('DN-1');
    await settle(tester);
    expect(form.getPackedQtyForDnItem('row-1'), 156);
    expect(find.textContaining('may be out of date'), findsOneWidget);

    api.error = null;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.textContaining('may be out of date'), findsNothing);
  });

  testWidgets('figures on screen follow a refresh', (tester) async {
    final api = PackingSlipApi([slipRow('PS-2', 'row-1', 156)]);
    await openPackingSlip(tester, api);
    expect(find.text('156 / 312'), findsOneWidget);
    // On the strip, and on the row.
    expect(find.text('Case 2 · 156'), findsOneWidget);
    expect(find.text('Case 2 · Qty 156'), findsOneWidget);

    api.rows = [slipRow('PS-2', 'row-1', 200)];
    PackingSlipProvider.notifyChanged('DN-1');
    await settle(tester);
    expect(find.text('200 / 312'), findsOneWidget);
    expect(find.textContaining('156'), findsNothing);
  });
}
