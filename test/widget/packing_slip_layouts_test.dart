// The two layouts of the Packing Slip form, and moving between the cases of a
// Delivery Note. The open slip is PS-1; see the kit for the server.
import 'dart:async';

// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/services/data_wedge_service.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/global_widgets/animated_expand_icon.dart';
import 'package:multimax/app/modules/global_widgets/barcode_input_widget.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/item_image.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_outline_sheet.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_case.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_fields.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_case_strip.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dock.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_nested.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_tabs.dart';
import 'package:multimax/app/shared/pos_upload/item_group_card.dart';

import '../support/delivery_note_fixture.dart';
import '../support/packing_slip_form_kit.dart';

const _phone = Size(390, 844);

/// Shows the case and the whole note at once.
const _tallPhone = Size(390, 1400);

/// PS-1 holds 156 of the first row, PS-2 100, and PS-3 is submitted.
PackingSlipApi _threeCases() => PackingSlipApi([
  slipRow('PS-1', 'row-1', 156),
  slipRow('PS-2', 'row-1', 100),
  slipRow('PS-3', 'row-2', 12, docstatus: 1),
], serials: 2);

Future<PackingSlipFormController> _open(
  WidgetTester tester,
  PackingSlipApi api, {
  PackingSlipLayout layout = PackingSlipLayout.combined,
  String mode = 'edit',
}) => openPackingSlip(tester, api, layout: layout, mode: mode, size: _phone);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
}

/// Changes the quantity of the only row without saving it.
void _change(PackingSlipFormController form, double qty) {
  final slip = form.packingSlip.value!;
  form.packingSlip.value = slip.copyWith(
    items: [slip.items.single.copyWith(qty: qty)],
  );
  form.isDirty.value = true;
}

/// The heading [title] with [value] beside it.
Finder _heading(String title, String value) => find.byWidgetPredicate((it) {
  if (it is! Wrap) return false;
  final first = it.children.first;
  final last = it.children.last;
  return first is Text &&
      first.data == title &&
      last is Wrap &&
      (last.children.last as Text).data == value;
});

/// The case's chip in the strip.
Finder _case(String label) => find.descendant(
  of: find.byType(PackingSlipCaseStrip),
  matching: find.text(label),
);

Future<void> _tapCase(WidgetTester tester, String label) async {
  await tester.ensureVisible(_case(label));
  await settle(tester);
  await _tap(tester, _case(label));
}

bool _enabled(WidgetTester tester, String tooltip) =>
    tester
        .widget<IconButton>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed !=
    null;

void main() {
  tearDown(Get.reset);

  group('cases', () {
    testWidgets('the strip loads the case in place', (tester) async {
      final form = await _open(tester, _threeCases());
      final note = form.linkedDeliveryNote.value;
      expect(_heading('Case 1', '156 Nos'), findsOneWidget);

      await _tapCase(tester, 'Case 2 · 100');
      expect((form.name, form.mode), ('PS-2', 'edit'));
      expect(_heading('Case 2', '100 Nos'), findsOneWidget);
      expect(_heading('Case 1', '156 Nos'), findsNothing);
      // The note is the same, whichever case is open.
      expect(_heading('Delivery Note', '356 left'), findsOneWidget);
      expect(find.text('268 of 624 packed in 3 cases'), findsOneWidget);
      expect(find.text('Total Qty in Case 2'), findsOneWidget);
      expect(form.isDirty.value, isFalse);
      expect(form.linkedDeliveryNote.value, same(note));
      // The case left behind still counts.
      expect(form.getPackedQtyForDnItem('row-1'), 256);

      await _tapCase(tester, 'Case 1 · 156');
      expect(form.packingSlip.value!.name, 'PS-1');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a submitted case can be read, not changed', (tester) async {
      final form = await _open(tester, _threeCases());
      await form.openCase(form.cases.last);
      await settle(tester);
      expect(form.packingSlip.value!.status, 'Submitted');
      expect(find.byType(BarcodeInputWidget), findsNothing);
      expect(find.text('Save'), findsNothing);
      expect(find.text('Saved'), findsNothing);

      await _tap(tester, find.text('56 left'));
      expect(form.isItemSheetOpen.value, isFalse);
      await form.scanBarcode('BELT');
      await tester.pump();
      expect(form.isItemSheetOpen.value, isFalse);
      expect(find.textContaining('Case 3 is Submitted'), findsOneWidget);
      await closeSheet(tester);
    });

    testWidgets('unsaved changes are saved before the case is left', (
      tester,
    ) async {
      final api = _threeCases();
      final form = await _open(tester, api);
      _change(form, 150);
      await form.openCase(form.cases[1]);
      await settle(tester);
      expect(api.saved, ['PS-1']);
      expect(form.packingSlip.value!.name, 'PS-2');
      expect(form.getPackedQtyForDnItem('row-1'), 250);
      await closeSheet(tester);
    });

    for (final leave in [false, true]) {
      testWidgets('a failed save asks first, leave: $leave', (tester) async {
        final api = _threeCases()..saveError = 500;
        final form = await _open(tester, api);
        _change(form, 150);
        unawaited(form.openCase(form.cases[1]));
        await settle(tester);
        expect(find.text('Leave without saving?'), findsOneWidget);
        if (leave) {
          await _tap(tester, find.text('Leave'));
        } else {
          Get.back<void>();
          await settle(tester);
        }
        expect(form.packingSlip.value!.name, leave ? 'PS-2' : 'PS-1');
        expect(form.isDirty.value, !leave);
        expect(form.switchingTo.value, isNull);
        await closeSheet(tester);
      });
    }

    testWidgets('a scan waits for the case that is being opened', (
      tester,
    ) async {
      final api = _threeCases();
      // The test font is wide: the item sheet needs the room.
      final form = await openPackingSlip(tester, api);
      api.openGate = Completer();
      unawaited(form.openCase(form.cases[1]));
      unawaited(form.scanBarcode('BELT'));
      await settle(tester);
      expect(form.isItemSheetOpen.value, isFalse);
      expect(form.packingSlip.value!.name, 'PS-1');

      api.openGate!.complete();
      await settle(tester);
      expect(form.packingSlip.value!.name, 'PS-2');
      expect(form.isItemSheetOpen.value, isTrue);
      await closeSheet(tester);
    });

    testWidgets('a case that does not open keeps the old one', (tester) async {
      final api = _threeCases();
      final form = await _open(tester, api);
      api.openError = 500;
      unawaited(form.openCase(form.cases[1]));
      unawaited(form.scanBarcode('BELT'));
      await settle(tester);
      expect((form.name, form.packingSlip.value!.name), ('PS-1', 'PS-1'));
      expect(
        form.isItemSheetOpen.value,
        isFalse,
        reason: 'the scan is dropped',
      );
      expect(form.canSwitchCase, isTrue);
      await closeSheet(tester);
    });

    testWidgets('a new case takes the number after the highest', (
      tester,
    ) async {
      final api = _threeCases()..caseNos['PS-3'] = 7;
      final form = await _open(tester, api);
      // Somebody else starts case 8 meanwhile.
      api.caseNos['PS-9'] = 8;
      api.rows = [...api.rows, slipRow('PS-9', 'row-2', 10)];
      await form.newCase();
      await settle(tester);
      expect(form.packingSlip.value!.fromCaseNo, 9);
      expect(find.text('Case 9 is empty'), findsOneWidget);
      expect(form.cases.last.isOpen, isTrue);
      // An empty case cannot be followed by another.
      expect(_enabled(tester, 'New case'), isFalse);
      expect(api.created, isEmpty);

      // It is left without a question: nothing was packed.
      await form.openCase(form.cases[form.cases.length - 2]);
      await settle(tester);
      expect(form.packingSlip.value!.name, 'PS-9');
      expect(api.created, isEmpty);
      await closeSheet(tester);
    });

    testWidgets('a new case is created with its first item', (tester) async {
      final api = _threeCases();
      final form = await _open(tester, api);
      await form.newCase();
      await settle(tester);
      await _tap(tester, find.text('56 left'));
      expect(itemSheet.qtyInfoText, 'Remaining: 56.00');
      expect(acceptsQty(57), isFalse);
      expect(acceptsQty(20), isTrue);
      unawaited(form.addItem());
      await settle(tester);
      await closeSheet(tester);
      expect(api.created.single['from_case_no'], 4);
      expect((form.name, form.mode), ('PS-4', 'edit'));
      expect(form.cases, hasLength(4));
      expect(form.getPackedQtyForDnItem('row-1'), 276);
    });

    testWidgets('the case list opens the case picked', (tester) async {
      final form = await _open(tester, _threeCases());
      await _tap(tester, find.byTooltip('All cases'));
      expect(find.text('Cases of DN-1'), findsOneWidget);
      expect(find.text('Submitted'), findsOneWidget);
      await _tap(tester, find.text('PS-2'));
      expect(form.packingSlip.value!.name, 'PS-2');
      await closeSheet(tester);
    });

    testWidgets('unreadable slips leave the open case alone', (tester) async {
      final form = await _open(tester, _threeCases()..error = 403);
      expect(form.cases.single.slip, 'PS-1');
      expect(form.canStartNewCase, isFalse);
      expect(find.textContaining('You may not read'), findsOneWidget);
    });
  });

  testWidgets('Combined: the case above, the whole note below', (tester) async {
    final form = await openPackingSlip(tester, _threeCases(), size: _tallPhone);
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final inCase = find.byIcon(Icons.edit_outlined);
    final ofCase = _heading('Case 1', '156 Nos');
    final ofNote = _heading('Delivery Note', '356 left');
    final packed = find.text('268 of 624 packed in 3 cases');
    expect(inCase, findsOneWidget);
    expect(top(ofCase), lessThan(top(inCase)));
    expect(top(inCase), lessThan(top(ofNote)));
    expect(top(ofNote), lessThan(top(packed)));
    expect(top(packed), lessThan(top(find.text('56 left'))));
    expect(top(find.text('56 left')), lessThan(top(find.text('300 left'))));
    expect(find.text('2. Name of BELT'), findsOneWidget);
    expect(find.textContaining('Other cases'), findsNothing);
    expect(find.text('Still to pack'), findsNothing);
    // Everything packed, whichever case it is in: 268 of 624.
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(268 / 624, 0.001));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -150));
    await settle(tester);
    await _tap(tester, find.text('300 left'));
    expect(form.currentItemDnDetail, 'row-2');
    await closeSheet(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 150));
    await settle(tester);
    // The row on top changes what the case holds.
    await _tap(tester, inCase);
    expect(form.isEditing.value, isTrue);
    expect(form.currentItemDnDetail, 'row-1');
    await closeSheet(tester);
  });

  testWidgets('Combined: both sections are as wide as the screen', (
    tester,
  ) async {
    await openPackingSlip(tester, _threeCases(), size: _tallPhone);
    for (final it in tester.renderObjectList<RenderBox>(
      find.byType(PackingRowShell),
    )) {
      expect(it.localToGlobal(Offset.zero).dx, 0);
      expect(it.size.width, _tallPhone.width);
    }
    // Their text starts where the headings do.
    expect(
      tester.getTopLeft(find.text('2. Name of BELT')).dx,
      tester.getTopLeft(find.text('Delivery Note')).dx,
    );
  });

  testWidgets('Combined: every item of the case is listed', (tester) async {
    await openPackingSlip(
      tester,
      PackingSlipApi([
        for (var i = 1; i <= 12; i++) slipRow('PS-1', 'row-$i', 5),
      ], serials: 12),
      size: const Size(800, 3000),
    );
    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(12));
  });

  group('Combined: a full case', () {
    // Ten rows in the open case, ten left on the note.
    Future<PackingSlipFormController> openFull(WidgetTester tester) =>
        openPackingSlip(
          tester,
          PackingSlipApi([
            for (var i = 1; i <= 10; i++) slipRow('PS-1', 'row-$i', 312),
          ], serials: 20),
          size: const Size(800, 900),
        );
    final list = find.byType(CustomScrollView);
    double offset(WidgetTester tester) =>
        tester.widget<CustomScrollView>(list).controller!.offset;

    testWidgets('a scanned item is on top and in sight', (tester) async {
      final form = await openFull(tester);
      await tester.drag(list, const Offset(0, -600));
      await settle(tester);
      expect(offset(tester), greaterThan(300));
      await form.scanBarcode('BELT');
      await settle(tester);
      expect(form.currentItemDnDetail, 'row-11');
      expect(acceptsQty(5), isTrue);
      unawaited(form.addItem());
      await settle(tester);
      final row = find.text('5');
      expect(row.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(row).dy,
        lessThan(tester.getTopLeft(find.text('10. Name of BELT').first).dy),
      );
      expect(find.text('5 Nos of BELT added to Case 1'), findsOneWidget);
      await closeSheet(tester);
    });

    testWidgets('the last one packed is on top, whatever its serial', (
      tester,
    ) async {
      final api = PackingSlipApi([slipRow('PS-1', 'row-5', 100)], serials: 5);
      final form = await openPackingSlip(tester, api);
      for (final index in [3, 1]) {
        tapRow(form, index);
        await settle(tester);
        unawaited(form.addItem());
        await settle(tester);
      }
      List<String> shown() => [
        for (final row in form.rowsLastPackedFirst) row.dnDetail,
      ];
      expect(shown(), ['row-2', 'row-4', 'row-5']);
      double top(int serial) =>
          tester.getTopLeft(find.text('$serial. Name of BELT').first).dy;
      expect(top(2), lessThan(top(4)));
      expect(top(4), lessThan(top(5)));
      // The slip comes back sorted by serial.
      await form.reloadDocument();
      await settle(tester);
      expect(shown(), ['row-2', 'row-4', 'row-5']);
      await closeSheet(tester);
    });

    testWidgets('a tapped item leaves the list where it was', (tester) async {
      final form = await openFull(tester);
      final row = find.text('13. Name of BELT').hitTestable();
      await tester.dragUntilVisible(row, list, const Offset(0, -200));
      await settle(tester);
      final before = tester.getTopLeft(row).dy;
      final scrolled = offset(tester);
      // It goes into the case, out of sight above, and stays pending.
      form.prepareSheetForAdd(form.linkedDeliveryNote.value!.items[12]);
      await settle(tester);
      expect(acceptsQty(5), isTrue);
      unawaited(form.addItem());
      await settle(tester);
      expect(form.packingSlip.value!.items, hasLength(11));
      // Its card grew by the tag of the case, below its title.
      expect(tester.getTopLeft(row).dy, closeTo(before, 1));
      expect(offset(tester), greaterThan(scrolled + 20));
      // Removed again, the case is shorter and the list still where it was.
      form.packingSlip.value = form.packingSlip.value!.copyWith(
        items: [
          for (final item in form.packingSlip.value!.items)
            if (item.dnDetail != 'row-13') item,
        ],
      );
      await settle(tester);
      expect(tester.getTopLeft(row).dy, closeTo(before, 1));
      await closeSheet(tester);
    });

    for (final (name, scroll) in [
      ('partly in sight', 330.0),
      ('just out of sight', 860.0),
    ]) {
      testWidgets('a tapped item with the case $name', (tester) async {
        final form = await openPackingSlip(
          tester,
          PackingSlipApi([
            for (var i = 1; i <= 6; i++) slipRow('PS-1', 'row-$i', 5),
          ], serials: 20),
          size: const Size(800, 900),
        );
        await tester.drag(list, Offset(0, -scroll));
        await settle(tester);
        final last = find.byIcon(Icons.edit_outlined).hitTestable();
        expect(last, scroll < 500 ? findsWidgets : findsNothing);
        final row = find.text('1. Name of BELT').last;
        final before = tester.getTopLeft(row).dy;
        form.prepareSheetForAdd(form.linkedDeliveryNote.value!.items[12]);
        await settle(tester);
        expect(acceptsQty(5), isTrue);
        unawaited(form.addItem());
        await settle(tester);
        expect(form.packingSlip.value!.items, hasLength(7));
        expect(tester.getTopLeft(row).dy, closeTo(before, 1));
        await closeSheet(tester);
      });
    }

    testWidgets('a short case just out of sight loses a row', (tester) async {
      final form = await openPackingSlip(
        tester,
        PackingSlipApi([
          slipRow('PS-1', 'row-1', 5),
          slipRow('PS-1', 'row-2', 5),
        ], serials: 20),
        size: const Size(800, 900),
      );
      final headline = _heading('Delivery Note', '6230 left');
      // The headline ends up right below the strip.
      final strip = tester.getBottomLeft(find.byType(PackingSlipCaseStrip)).dy;
      final top = tester.getTopLeft(headline).dy;
      tester.widget<CustomScrollView>(list).controller!.jumpTo(top - strip);
      await settle(tester);
      final row = find.text('1. Name of BELT').last;
      final before = tester.getTopLeft(row).dy;
      form.packingSlip.value = form.packingSlip.value!.copyWith(
        items: form.packingSlip.value!.items.sublist(1),
      );
      await settle(tester);
      expect(tester.getTopLeft(row).dy, closeTo(before, 1));
      expect(tester.takeException(), isNull);
      await closeSheet(tester);
    });

    testWidgets('the first item of a new case leaves the list', (tester) async {
      final form = await openPackingSlip(
        tester,
        PackingSlipApi([slipRow('PS-1', 'row-1', 5)], serials: 20),
        size: const Size(800, 900),
      );
      await form.newCase();
      await settle(tester);
      await tester.drag(list, const Offset(0, -500));
      await settle(tester);
      final row = find.textContaining('5. Name of BELT');
      final before = tester.getTopLeft(row).dy;
      form.prepareSheetForAdd(form.linkedDeliveryNote.value!.items[12]);
      await settle(tester);
      expect(acceptsQty(5), isTrue);
      unawaited(form.addItem());
      await settle(tester);
      expect(
        find.byIcon(Icons.edit_outlined, skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.getTopLeft(row).dy, closeTo(before, 1));
      await closeSheet(tester);
    });

    testWidgets('a case that does not open leaves the list', (tester) async {
      final api = PackingSlipApi([
        for (var i = 1; i <= 10; i++) slipRow('PS-1', 'row-$i', 5),
        slipRow('PS-2', 'row-11', 5),
      ], serials: 20);
      final form = await openPackingSlip(
        tester,
        api,
        size: const Size(800, 900),
      );
      await tester.drag(list, const Offset(0, -1200));
      await settle(tester);
      final before = offset(tester);
      expect(before, greaterThan(500));
      api.openError = 500;
      await form.openCase(form.cases.last);
      await settle(tester);
      expect(form.packingSlip.value!.name, 'PS-1');
      expect(offset(tester), before);
      await closeSheet(tester);
    });

    testWidgets('another case starts at its top', (tester) async {
      final form = await openPackingSlip(
        tester,
        PackingSlipApi([
          for (var i = 1; i <= 10; i++) slipRow('PS-1', 'row-$i', 312),
          slipRow('PS-2', 'row-11', 5),
        ], serials: 20),
        size: const Size(800, 900),
      );
      await tester.drag(list, const Offset(0, -1200));
      await settle(tester);
      await form.openCase(form.cases.last);
      await settle(tester);
      expect(offset(tester), 0);
      expect(find.byIcon(Icons.edit_outlined).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('a scan while a sheet is open', () {
    final refused = find.textContaining('Scan not added');

    testWidgets('is refused above the item sheet', (tester) async {
      final api = _threeCases();
      final form = await openPackingSlip(tester, api);
      await form.scanBarcode('BELT');
      await settle(tester);
      expect(form.isItemSheetOpen.value, isTrue);
      expect(refused, findsNothing);
      await form.scanBarcode('BELT');
      await settle(tester);
      expect(refused.hitTestable(), findsOneWidget);
      expect(
        find.text(
          'Scan not added: BELT. Finish BELT first, then scan it again.',
        ),
        findsOneWidget,
      );
      expect(tester.getTopLeft(refused).dy, lessThan(100));
      expect(api.saved, isEmpty);
      await closeSheet(tester);
      expect(refused, findsNothing);
    });

    testWidgets('is refused from the scanner, whatever closed over the sheet', (
      tester,
    ) async {
      final form = await openPackingSlip(tester, _threeCases());
      tapRow(form);
      await settle(tester);
      unawaited(Get.dialog<void>(const Text('Over the sheet')));
      await settle(tester);
      Get.back<void>();
      await settle(tester);
      Get.find<DataWedgeService>().scannedCode.value = 'BELT';
      await settle(tester);
      expect(refused, findsOneWidget);
      await closeSheet(tester);
    });

    testWidgets('is refused when it was looked up meanwhile', (tester) async {
      final form = await openPackingSlip(tester, _threeCases());
      unawaited(form.scanBarcode('BELT'));
      unawaited(form.scanBarcode('BELT'));
      await settle(tester);
      expect(refused, findsOneWidget);
      await closeSheet(tester);
    });

    testWidgets('is refused above the case list', (tester) async {
      final form = await _open(tester, _threeCases());
      await _tap(tester, find.byTooltip('All cases'));
      await form.scanBarcode('BELT');
      await settle(tester);
      expect(form.isItemSheetOpen.value, isFalse);
      expect(find.textContaining('Close this first'), findsOneWidget);
      Get.back<void>();
      await closeSheet(tester);
    });

    testWidgets('the batch of the same label says nothing', (tester) async {
      final form = await openPackingSlip(tester, _threeCases());
      await form.scanBarcode('BELT');
      await settle(tester);
      form.currentBatchNo = 'BELT-A1';
      await form.scanBarcode('BELT-A1');
      await settle(tester);
      expect(refused, findsNothing);
      await form.scanBarcode('BELT-B2');
      await settle(tester);
      expect(refused, findsOneWidget, reason: 'another batch');
      await closeSheet(tester);
    });
  });

  testWidgets('an item added while the last one is saved is kept', (
    tester,
  ) async {
    for (final mode in ['edit', 'new']) {
      final api = PackingSlipApi(
        mode == 'new' ? [] : [slipRow('PS-1', 'row-1', 100)],
        serials: 3,
      );
      final form = await openPackingSlip(tester, api, mode: mode);
      api.saveGate = Completer();
      for (final index in [1, 2]) {
        tapRow(form, index);
        await settle(tester);
        unawaited(form.addItem());
        await settle(tester);
      }
      api.saveGate!.complete();
      await settle(tester);
      expect(
        [
          for (final row in api.rows)
            if (row.dnDetail != 'row-1') row.dnDetail,
        ],
        ['row-2', 'row-3'],
        reason: mode,
      );
      expect(api.created, hasLength(mode == 'new' ? 1 : 0));
      expect(form.isDirty.value, isFalse);
      final items = form.packingSlip.value!.items;
      expect(items.map((it) => it.dnDetail), containsAll(['row-2', 'row-3']));
      expect(items.every((it) => it.name.isNotEmpty), isTrue);
      await closeSheet(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      Get.reset();
    }
  });

  testWidgets('a reload during a save does not take back what was packed', (
    tester,
  ) async {
    final api = PackingSlipApi([slipRow('PS-1', 'row-1', 100)], serials: 3);
    final form = await openPackingSlip(tester, api);
    // The form is told of a save; the answer comes while row 2 is saved.
    api.openGate = Completer();
    unawaited(form.reloadDocument());
    await tester.pump();
    api.saveGate = Completer();
    form.packingSlip.value = form.packingSlip.value!.copyWith(
      items: [
        ...form.packingSlip.value!.items,
        form.packingSlip.value!.items.single.copyWith(
          name: '',
          dnDetail: 'row-2',
          qty: 7,
        ),
      ],
    );
    form.isDirty.value = true;
    unawaited(form.saveDocument());
    await tester.pump();
    api.openGate!.complete();
    await settle(tester);
    expect(form.packingSlip.value!.items, hasLength(2));
    api.saveGate!.complete();
    await settle(tester);
    expect(api.rows.map((row) => row.dnDetail), ['row-1', 'row-2']);
    expect(form.packingSlip.value!.items, hasLength(2));
    expect(form.isDirty.value, isFalse);
    expect(api.saved, ['PS-1']);
    await closeSheet(tester);
  });

  testWidgets('of two reloads the later one counts', (tester) async {
    final api = PackingSlipApi([slipRow('PS-1', 'row-1', 100)], serials: 3);
    final form = await openPackingSlip(tester, api);
    final gates = [Completer<void>(), Completer<void>()];
    for (final gate in gates) {
      api.openGate = gate;
      unawaited(form.fetchDocument());
      await tester.pump();
    }
    gates.first.complete();
    await settle(tester);
    // Somebody else saved between the two answers.
    api.rows = [slipRow('PS-1', 'row-1', 60)];
    gates.last.complete();
    await settle(tester);
    expect(form.packingSlip.value!.items.single.qty, 60);
    await closeSheet(tester);
  });

  testWidgets('its own save is not reloaded', (tester) async {
    final api = PackingSlipApi([slipRow('PS-1', 'row-1', 100)], serials: 3);
    final form = await openPackingSlip(tester, api);
    _change(form, 90);
    await form.saveDocument();
    final before = form.packingSlip.value;
    await form.triggerRemoteUpdateForTest('2026-12-28 10:00:00');
    await settle(tester);
    expect(form.packingSlip.value, same(before));
    await form.triggerRemoteUpdateForTest('2026-12-28 10:05:00');
    await settle(tester);
    expect(form.packingSlip.value, isNot(same(before)));
    await closeSheet(tester);
  });

  testWidgets('a row is changed and removed while it is saved', (tester) async {
    final api = PackingSlipApi([slipRow('PS-1', 'row-1', 100)], serials: 3);
    final form = await openPackingSlip(tester, api);
    api.saveGate = Completer();
    for (final index in [1, 2]) {
      tapRow(form, index);
      await settle(tester);
      unawaited(form.addItem());
      await settle(tester);
    }
    PackingSlipItem row(String dnDetail) => form.packingSlip.value!.items
        .firstWhere((it) => it.dnDetail == dnDetail);
    // Neither has a name yet.
    form.deleteItem(row('row-2'));
    await settle(tester);
    await tester.tap(find.byType(ElevatedButton).last);
    await settle(tester);
    expect(form.packingSlip.value!.items, hasLength(2));
    unawaited(form.editItem(row('row-3')));
    await settle(tester);
    api.saveGate!.complete();
    await settle(tester);
    expect(acceptsQty(9), isTrue);
    unawaited(form.addItem());
    await settle(tester);
    await closeSheet(tester);
    expect(
      {for (final row in api.rows) row.dnDetail: row.qty},
      {'row-1': 100, 'row-3': 9},
    );
  });

  testWidgets('a changed quantity is named', (tester) async {
    final form = await openPackingSlip(tester, _threeCases());
    unawaited(form.editItem(form.packingSlip.value!.items.single));
    await settle(tester);
    expect(acceptsQty(120), isTrue);
    unawaited(form.addItem());
    await settle(tester);
    expect(find.text('BELT in Case 1 is now 120 Nos'), findsOneWidget);
    await closeSheet(tester);
  });

  testWidgets('Combined: nothing left', (tester) async {
    final form = await _open(
      tester,
      PackingSlipApi([slipRow('PS-1', 'row-1', 312)]),
    );
    expect(_heading('Case 1', '312 Nos'), findsOneWidget);
    expect(_heading('Delivery Note', 'Nothing left'), findsOneWidget);
    expect(find.text('312 of 312 packed in 1 case'), findsOneWidget);
    expect(form.canStartNewCase, isFalse);
    expect(form.shownFilter, 'All');
    expect(find.text('312 / 312'), findsOneWidget);
  });

  testWidgets('Combined: an empty case has no heading and is not counted', (
    tester,
  ) async {
    final form = await _open(tester, _threeCases());
    await form.newCase();
    await settle(tester);
    expect(find.text('Case 4 is empty'), findsOneWidget);
    expect(_heading('Case 4', '0'), findsNothing);
    expect(find.text('268 of 624 packed in 3 cases'), findsOneWidget);
  });

  testWidgets('Combined: no count of cases that cannot be read', (
    tester,
  ) async {
    await _open(tester, _threeCases()..error = 403);
    expect(_heading('Case 1', '156 Nos'), findsOneWidget);
    expect(find.text('156 of 624 packed'), findsOneWidget);
  });

  testWidgets('Combined: more than the note asks for fills it, no more', (
    tester,
  ) async {
    await _open(
      tester,
      PackingSlipApi([
        slipRow('PS-1', 'row-1', 300),
        slipRow('PS-2', 'row-1', 100),
      ], serials: 2),
    );
    expect(_heading('Delivery Note', '312 left'), findsOneWidget);
    expect(find.text('312 of 624 packed in 2 cases'), findsOneWidget);
  });

  testWidgets('Combined: a case of rows the note does not have', (
    tester,
  ) async {
    await _open(
      tester,
      PackingSlipApi([
        slipRow('PS-1', 'row-1', 156),
        slipRow('PS-2', 'gone-9', 100),
      ], serials: 2),
    );
    expect(find.text('156 of 624 packed in 1 case'), findsOneWidget);
  });

  test('a slip can stand for more than one case', () {
    PackingCase slip(int from, int to) => PackingCase(
      slip: 'S',
      docstatus: 0,
      fromCaseNo: from,
      toCaseNo: to,
      qty: 1,
    );
    expect(slip(3, 6).count, 4);
    expect(slip(3, 3).count, 1);
    expect(slip(3, 0).count, 1);
    expect(slip(0, 0).count, 1);
  });

  testWidgets('Combined: which case has the rest', (tester) async {
    await _open(tester, _threeCases());
    // On the row, and on the strip as the case total.
    expect(find.text('Case 2 · Qty 100'), findsOneWidget);
    expect(_case('Case 2 · 100'), findsOneWidget);
  });

  testWidgets('Combined: the filters', (tester) async {
    final form = await _open(
      tester,
      PackingSlipApi([
        slipRow('PS-1', 'row-1', 312),
        slipRow('PS-2', 'row-2', 12),
      ], serials: 3),
    );
    final chips = find.byWidgetPredicate(
      (it) => it is SelectableFilterChip && it.count != null,
    );
    expect(
      tester
          .widgetList<SelectableFilterChip>(chips)
          .map((it) => (it.label, it.count, it.selected)),
      [('Pending', 2, true), ('Completed', 1, false), ('All', 3, false)],
    );
    expect(find.text('312 / 312'), findsNothing);
    await _tap(tester, chips.at(1));
    expect(find.text('312 / 312'), findsOneWidget);
    expect(find.text('12 / 312'), findsNothing);

    // It stays for the next case, and says so when it shows nothing.
    await form.openCase(form.cases.last);
    await settle(tester);
    expect(form.shownFilter, 'Completed');
    form.linkedDeliveryNote.value = form.linkedDeliveryNote.value!.copyWith(
      items: form.linkedDeliveryNote.value!.items.sublist(1),
    );
    await settle(tester);
    expect(find.text('No items to display.'), findsOneWidget);
    // What the case holds stays above it.
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    // Nothing to tap is listed.
    await form.newCase();
    await settle(tester);
    expect(find.text('Scan the first item.'), findsOneWidget);
    await form.newCase();
    form.setFilter('Pending');
    await settle(tester);
    expect(find.text('Scan the first item, or tap one below.'), findsOneWidget);
  });

  testWidgets('a layout that was replaced opens Combined', (tester) async {
    await _open(tester, _threeCases());
    final storage = Get.find<StorageService>();
    for (final old in ['caseAndRest', 'checklist', 'unknown']) {
      await storage.savePackingSlipLayout('', old);
      expect(PackingSlipLayout.saved, PackingSlipLayout.combined, reason: old);
    }
    await storage.savePackingSlipLayout('', 'tabs');
    expect(PackingSlipLayout.saved, PackingSlipLayout.tabs);
  });

  group('Tabs', () {
    testWidgets('the status can be read on a narrow phone', (tester) async {
      await openPackingSlip(
        tester,
        PackingSlipApi([
          for (var i = 1; i <= 10; i++) slipRow('PS-1', 'row-$i', 312),
        ], serials: 12),
        layout: PackingSlipLayout.tabs,
        size: const Size(360, 800),
      );
      await _tap(tester, find.text('Items'));
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final status = find
          .descendant(
            of: find.byType(DocTypeFormHeader),
            matching: find.text('Draft'),
          )
          .hitTestable();
      expect(status, findsWidgets);
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: status.last, matching: find.byType(RichText)),
      );
      expect(text.didExceedMaxLines, isFalse);
      expect(
        text.size.width,
        greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity) - 0.5),
      );
    });

    Future<PackingSlipFormController> openItems(
      WidgetTester tester, [
      PackingSlipApi? api,
    ]) async {
      final form = await _open(
        tester,
        api ?? _threeCases(),
        layout: PackingSlipLayout.tabs,
      );
      await _tap(tester, find.text('Items'));
      return form;
    }

    testWidgets('Details first, Items with everything in closed cards', (
      tester,
    ) async {
      final form = await _open(
        tester,
        _threeCases(),
        layout: PackingSlipLayout.tabs,
      );
      for (final text in ['Customer', 'From Case No', 'PO Number']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byType(BarcodeInputWidget), findsNothing);

      await _tap(tester, find.text('Items'));
      expect(form.shownFilter, 'All');
      expect(find.byType(ItemGroupCard), findsNWidgets(2));
      expect(find.text('256 / 312'), findsNothing);
      expect(find.text('Total Qty'), findsOneWidget);
      expect(find.text('156'), findsOneWidget);
      expect(find.byType(BarcodeInputWidget), findsOneWidget);
      expect(find.text('End of list'), findsOneWidget);
    });

    testWidgets('one card is open at a time, also after the other tab', (
      tester,
    ) async {
      await openItems(tester);
      // Only the head of a card opens it.
      final cards = find.byType(AnimatedExpandIcon);
      await _tap(tester, cards.first);
      expect(find.text('256 / 312'), findsOneWidget);
      await _tap(tester, find.text('Details'));
      await _tap(tester, find.text('Items'));
      expect(find.text('256 / 312'), findsOneWidget);
      await _tap(tester, cards.last);
      expect(find.text('256 / 312'), findsNothing);
      expect(find.text('12 / 312'), findsOneWidget);
    });

    testWidgets('a row opens its quantity', (tester) async {
      final form = await openItems(tester);
      await _tap(tester, find.byType(AnimatedExpandIcon).last);
      await _tap(tester, find.text('12 / 312'));
      expect(form.currentItemDnDetail, 'row-2');
      await closeSheet(tester);
    });

    testWidgets('Save is in the header', (tester) async {
      final api = _threeCases();
      final form = await openItems(tester, api);
      _change(form, 150);
      await settle(tester);
      expect(find.text('150'), findsOneWidget);
      await _tap(tester, find.byTooltip('Save'));
      expect(api.saved, ['PS-1']);
      expect(form.isDirty.value, isFalse);
      await closeSheet(tester);
    });

    testWidgets('another case opens from the menu, on the same tab', (
      tester,
    ) async {
      final form = await openItems(tester);
      await _tap(tester, find.byTooltip('More'));
      await _tap(tester, find.text('All cases'));
      await _tap(tester, find.text('PS-2'));
      expect(form.packingSlip.value!.name, 'PS-2');
      expect(find.text('100'), findsOneWidget);
      expect(find.byType(BarcodeInputWidget), findsOneWidget);
      await _tap(tester, find.text('Details'));
      expect(find.text('PS-2').hitTestable(), findsWidgets);
      expect(tester.takeException(), isNull);
      await closeSheet(tester);
    });

    testWidgets('a submitted slip has no scan field', (tester) async {
      final form = await openItems(tester);
      await form.openCase(form.cases.last);
      await settle(tester);
      expect(find.byType(BarcodeInputWidget), findsNothing);
      expect(find.text('Total Qty'), findsOneWidget);
      await closeSheet(tester);
    });

    testWidgets('the Delivery Note can be read again', (tester) async {
      final form = await openItems(tester);
      form.linkedDeliveryNote.value = null;
      form.noteFailed.value = true;
      await settle(tester);
      expect(find.text('Retry'), findsOneWidget);
      await _tap(tester, find.text('Retry'));
      expect(find.byType(ItemGroupCard), findsNWidgets(2));
    });

    testWidgets('on its side the list keeps room', (tester) async {
      await openItems(tester);
      tester.view.physicalSize = _phone.flipped;
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(BarcodeInputWidget), findsOneWidget);
      expect(tester.getSize(find.byType(ListView)).height, greaterThan(100));
    });

    testWidgets('chosen from the menu, and left again', (tester) async {
      await _open(tester, _threeCases());
      await _tap(tester, find.byTooltip('More'));
      await _tap(tester, find.text('Change layout'));
      expect(find.textContaining('Both do the same'), findsOneWidget);
      await _tap(tester, find.text('Tabs'));
      expect(find.byType(PackingSlipTabs), findsOneWidget);
      expect(Get.find<StorageService>().getPackingSlipLayout(''), 'tabs');
      await _tap(tester, find.byTooltip('More'));
      await _tap(tester, find.text('Change layout'));
      await _tap(tester, find.text('Combined'));
      expect(find.byType(PackingSlipCaseStrip), findsOneWidget);
      expect(Get.find<StorageService>().getPackingSlipLayout(''), 'combined');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Details are in the menu', (tester) async {
    await _open(tester, _threeCases());
    await _tap(tester, find.byTooltip('More'));
    await _tap(tester, find.text('Details'));
    for (final text in ['Test Customer', 'From Case No', 'Modified', 'DN-1']) {
      expect(find.text(text), findsWidgets, reason: text);
    }
  });

  testWidgets('the header is only a toolbar', (tester) async {
    await _open(tester, _threeCases());
    expect(find.byType(DocTypeFormHeader), findsOneWidget);
    expect(tester.getTopLeft(_case('Case 1 · 156')).dy, lessThan(100));
  });

  testWidgets('the dock clears the navigation bar and the keyboard', (
    tester,
  ) async {
    await _open(tester, _threeCases());
    double fieldBottom() =>
        tester.getBottomLeft(find.byType(BarcodeInputWidget)).dy;
    final plain = fieldBottom();

    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    await settle(tester);
    expect(fieldBottom(), plain - 34);
    expect(find.text('Total Qty in Case 1'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await settle(tester);
    expect(fieldBottom(), plain - 300);
    expect(find.text('Total Qty in Case 1'), findsNothing);
    expect(find.byType(PackingSlipDock), findsOneWidget);
  });

  testWidgets('on its side the dock is one row', (tester) async {
    await _open(tester, _threeCases());
    final upright = tester.getSize(find.byType(PackingSlipDock)).height;
    tester.view.physicalSize = _phone.flipped;
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(PackingSlipDock)).height,
      lessThan(upright - 40),
    );
    expect(find.text('Total Qty in Case 1'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byType(BarcodeInputWidget), findsOneWidget);
  });

  for (final layout in PackingSlipLayout.values) {
    testWidgets('${layout.label} stays clear of a camera at the side', (
      tester,
    ) async {
      final inTabs = layout == PackingSlipLayout.tabs;
      await _open(tester, _threeCases(), layout: layout);
      if (inTabs) await _tap(tester, find.text('Items'));
      tester.view.physicalSize = _phone.flipped;
      tester.view.padding = const FakeViewPadding(left: 48);
      tester.view.viewPadding = const FakeViewPadding(left: 48);
      await settle(tester);
      for (final finder in [
        switch (layout) {
          PackingSlipLayout.combined => find.byTooltip('All cases'),
          PackingSlipLayout.tabs => find.byType(SelectableFilterChip).first,
        },
        find.text('PS-1').hitTestable(),
        find.text('All items linked to Delivery Note'),
        find.text('Total Qty in Case 1'),
      ]) {
        expect(tester.getTopLeft(finder).dx, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the open case stays in view when the phone is turned', (
    tester,
  ) async {
    final api = PackingSlipApi([
      for (var i = 1; i <= 6; i++) slipRow('PS-$i', 'row-1', 10),
    ], serials: 2);
    final form = await _open(tester, api, layout: PackingSlipLayout.combined);
    await form.openCase(form.cases.last);
    await settle(tester);
    final chip = find.descendant(
      of: find.byType(PackingSlipCaseStrip),
      matching: find.text('Case 6 · 10'),
    );
    expect(tester.getTopRight(chip).dx, lessThan(_phone.width));
    tester.view.physicalSize = const Size(1200, 390);
    await settle(tester);
    tester.view.physicalSize = _phone;
    await settle(tester);
    expect(tester.getTopRight(chip).dx, lessThan(_phone.width));
  });

  group('Variant Of and Item Group of what the case holds', () {
    PackingSlipApi api() {
      final api = PackingSlipApi([slipRow('PS-1', 'row-1', 156)], serials: 2);
      for (final row in api.existingNote!['items'] as List) {
        (row as Map)['custom_variant_of'] = 'ZK-309';
      }
      return api;
    }

    Finder inCase(Finder what) => find.descendant(
      of: find.ancestor(
        of: find.byIcon(Icons.edit_outlined),
        matching: find.byType(PackingRowShell),
      ),
      matching: what,
    );

    testWidgets('come from the Delivery Note row', (tester) async {
      await _open(tester, api());
      expect(inCase(find.text('BELT')), findsOneWidget);
      expect(inCase(find.text('ZK-309')), findsOneWidget);
      expect(inCase(find.text('Belts')), findsOneWidget);
    });

    testWidgets('are there for a row that is not saved yet', (tester) async {
      final form = await _open(tester, api());
      final slip = form.packingSlip.value!;
      form.packingSlip.value = slip.copyWith(
        items: [
          ...slip.items,
          PackingSlipItem.fromJson({
            'dn_detail': 'row-2',
            'item_code': 'NEW',
            'qty': 5,
          }),
        ],
      );
      await settle(tester);
      expect(inCase(find.text('NEW')), findsOneWidget);
      expect(inCase(find.text('ZK-309')), findsNWidgets(2));
      expect(find.text('Belts'), findsNWidgets(2));
    });

    testWidgets('the slip has the last word on Variant Of', (tester) async {
      final form = await _open(tester, api());
      final slip = form.packingSlip.value!;
      form.packingSlip.value = slip.copyWith(
        items: [slip.items.single.copyWith(customVariantOf: 'OWN')],
      );
      await settle(tester);
      expect(inCase(find.text('OWN')), findsOneWidget);
      expect(inCase(find.text('ZK-309')), findsNothing);
    });

    testWidgets('without the note the code stands alone', (tester) async {
      final form = await _open(tester, api());
      form.linkedDeliveryNote.value = null;
      await settle(tester);
      expect(inCase(find.text('BELT')), findsOneWidget);
      expect(find.text('Variant Of'), findsNothing);
      expect(find.text('Item Group'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('long ones wrap on a small screen with large text', (
      tester,
    ) async {
      final long = api();
      for (final row in long.existingNote!['items'] as List) {
        (row as Map)
          ..['custom_variant_of'] = 'STATE MILLED REVERSIBLE'
          ..['item_group'] = 'Straps and Buckles';
      }
      await openPackingSlip(
        tester,
        long,
        size: const Size(360, 800),
        textScale: 2,
      );
      expect(find.text('Straps and Buckles'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Nested fields', () {
    /// Serial 1 is BELT and STRAP, serial 2 BELT; the POS Upload names both.
    PackingSlipApi api({bool withUpload = true}) {
      final api =
          PackingSlipApi([
              slipRow('PS-1', 'row-1', 10),
              slipRow('PS-1', 'row-2', 20),
              slipRow('PS-1', 'row-3', 30),
            ], serials: 3)
            ..uom = 'Nos'
            ..codes['row-2'] = 'STRAP';
      final rows = api.existingNote!['items'] as List;
      (rows[0] as Map).addAll(<String, Object>{'idx': 1, 'batch_no': 'B-1'});
      (rows[1] as Map).addAll(<String, Object>{
        'idx': 2,
        'item_code': 'STRAP',
        'item_name': 'Name of STRAP',
        'item_group': 'Straps',
        'custom_invoice_serial_number': '1',
      });
      (rows[2] as Map)['custom_invoice_serial_number'] = '2';
      if (withUpload) {
        api.existingNote!['po_no'] = 'KA-1';
        api.posUpload = {
          'name': 'KA-1',
          'items': [
            {'idx': 1, 'item_name': 'Belt with Strap', 'quantity': 624},
            {'idx': 2, 'item_name': 'name of  belt', 'quantity': 312},
          ],
        };
      }
      return api;
    }

    Future<PackingSlipFormController> open(
      WidgetTester tester,
      PackingSlipApi api,
    ) => openPackingSlip(tester, api, size: const Size(800, 1800));

    final labels = [
      'Invoice Serial Number. Item Name',
      'Item Code',
      'Item Name',
      'Item Group',
      'Batch No',
      'Qty',
      'PS Qty / DN Qty',
    ];

    testWidgets('the POS Upload name is inside its row number', (tester) async {
      await open(tester, api());
      // In the case and in the note: once for both items of serial 1.
      expect(find.text('1. Belt with Strap'), findsNWidgets(2));
      expect(find.text('2. name of  belt'), findsNWidgets(2));
      // The item's own name where it says something else, twice in serial 1.
      expect(find.text('Name of BELT'), findsNWidgets(2));
      expect(find.text('Name of STRAP'), findsNWidgets(2));
    });

    testWidgets('without the POS Upload the note has the name', (tester) async {
      await open(tester, api(withUpload: false));
      expect(find.text('1. Name of BELT'), findsNWidgets(2));
      expect(find.text('2. Name of BELT'), findsNWidgets(2));
      expect(find.text('Name of BELT'), findsNothing);
      expect(find.text('Name of STRAP'), findsNWidgets(2));
    });

    testWidgets('an item in the case has its own Item Group', (tester) async {
      await open(tester, api());
      Finder inRows(String text) => find.descendant(
        of: find.byType(PackingRowShell),
        matching: find.text(text),
      );
      expect(inRows('Belts'), findsNWidgets(2));
      expect(inRows('Straps'), findsOneWidget);
    });

    testWidgets('the serial packed last is on top, whole', (tester) async {
      final form = await open(tester, api());
      tapRow(form, 1);
      await settle(tester);
      expect(acceptsQty(5), isTrue);
      unawaited(form.addItem());
      await settle(tester);
      expect(form.caseBySerial.keys.first, '1');
      expect(form.caseBySerial['1']!.map((it) => it.dnDetail), [
        'row-2',
        'row-1',
      ]);
      expect(form.caseBySerial['2'], hasLength(1));
      await closeSheet(tester);
    });

    testWidgets('rows without a serial keep their own names', (tester) async {
      final form = await open(tester, api());
      final slip = form.packingSlip.value!;
      form.packingSlip.value = slip.copyWith(
        items: [
          for (final item in slip.items)
            item.copyWith(customInvoiceSerialNumber: ''),
        ],
      );
      await settle(tester);
      expect(form.caseBySerial.keys, ['0']);
      expect(find.text('No invoice serial'), findsOneWidget);
    });

    Future<void> openFields(WidgetTester tester) async {
      await _tap(tester, find.byTooltip('Fields'));
      expect(find.byType(FieldsOutlineSheet), findsOneWidget);
    }

    Future<void> closeFields(WidgetTester tester) async {
      Navigator.of(tester.element(find.byType(FieldsOutlineSheet))).pop();
      await settle(tester);
    }

    testWidgets('labels are shown first, hidden from Fields, and back', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, api());
      for (final label in labels) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      await _tap(tester, find.byTooltip('More'));
      expect(find.text('Hide field labels'), findsNothing);
      expect(find.text('Details'), findsOneWidget);
      await _tap(tester, find.text('Details'));
      Navigator.of(tester.element(find.text('Delivery Note').last)).pop();
      await settle(tester);

      await openFields(tester);
      await _tap(tester, find.byKey(const ValueKey('field-labels')));
      await closeFields(tester);
      for (final label in labels) {
        expect(find.text(label), findsNothing, reason: label);
      }
      // What a bare number would not say stays.
      expect(find.textContaining('POS Qty 624'), findsOneWidget);
      expect(find.text('Row #1'), findsOneWidget);
      expect(find.text('Total Qty'), findsOneWidget);
      // A screen reader still names the fields.
      expect(find.bySemanticsLabel(RegExp('Item Code BELT')), findsWidgets);

      await openFields(tester);
      await _tap(tester, find.byKey(const ValueKey('field-labels')));
      await closeFields(tester);
      for (final label in labels) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      semantics.dispose();
    });

    testWidgets('labels hidden in an earlier version stay hidden', (
      tester,
    ) async {
      final form = await open(tester, api());
      (Get.find<StorageService>() as FakeStorage).packingFieldLabels = false;
      final next = OfflinePackingSlipForm();
      addTearDown(next.rowFields.dispose);
      addTearDown(next.rowLayout.dispose);
      expect(form.rowOutline.labelled, isTrue);
      expect(next.rowOutline.labelled, isFalse);
    });

    testWidgets('fields are hidden, moved and nested from Fields', (
      tester,
    ) async {
      final form = await open(tester, api());
      Finder inCase(String text) => find.descendant(
        of: find.byType(PackingItemBody),
        matching: find.text(text),
      );
      await openFields(tester);
      // The image, code and quantity stay where they are.
      for (final key in ['serial', 'image', 'item_code', 'qty']) {
        expect(find.byKey(ValueKey(('handle', key))), findsNothing);
      }
      expect(find.text('Always shown'), findsNWidgets(3));
      expect(find.text('Columns'), findsNothing);
      for (final key in ['image', 'pos_name', 'variant_of']) {
        await _tap(tester, find.byKey(ValueKey(('show', key))));
      }
      await closeFields(tester);
      expect(find.byType(ItemThumbnail), findsNothing);
      expect(inCase('Variant Of'), findsNothing);
      expect(find.text('1. Belt with Strap'), findsNothing);
      expect(find.text('Invoice Serial Number'), findsNWidgets(4));
      // Without the name of the serial each item has its own.
      expect(inCase('Name of BELT'), findsNWidgets(2));

      // The Batch No beside the quantity; only the note's row has one here.
      form.rowLayout.setLayout(
        form.rowOutline.putInside('batch_no', 'qty').toLayout(0),
      );
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(PackingFigure),
          matching: find.text('B-1'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('an only item keeps what is inside its quantity', (
      tester,
    ) async {
      final one = api();
      one.rows.removeWhere((row) => row.dnDetail != 'row-1');
      final form = await open(tester, one);
      Finder figure() => find.descendant(
        of: find.byType(PackingItemBody),
        matching: find.byType(PackingFigure),
      );
      expect(figure(), findsNothing);
      form.rowLayout.setLayout(
        form.rowOutline.putInside('batch_no', 'qty').toLayout(0),
      );
      await settle(tester);
      expect(figure(), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('Fields fits a small phone, text $scale', (tester) async {
        await openPackingSlip(
          tester,
          api(),
          size: const Size(360, 640),
          textScale: scale,
        );
        await openFields(tester);
        expect(tester.takeException(), isNull);
        final name = find.byKey(const ValueKey(('settings', 'item_code')));
        await tester.scrollUntilVisible(
          name,
          100,
          scrollable: find
              .descendant(
                of: find.byType(FieldsOutlineSheet),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await settle(tester);
        await _tap(tester, name);
        expect(find.byTooltip('Back to Fields'), findsOneWidget);
        await tester.drag(
          find.byType(CustomScrollView).last,
          const Offset(0, -400),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }

    for (final labelled in [true, false]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('fit a small phone, labels $labelled, text $scale', (
          tester,
        ) async {
          final form = await openPackingSlip(
            tester,
            api(),
            size: const Size(360, 800),
            textScale: scale,
          );
          if (!labelled) {
            form.rowLayout.setLayout(
              withoutLabels(packingSlipFields, packingSlipFieldsLayout),
            );
          }
          await settle(tester);
          for (var i = 0; i < 6; i++) {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -600),
            );
            await settle(tester);
            expect(tester.takeException(), isNull);
          }
        });
      }
    }
  });

  group('Item Image of what the case holds', () {
    PackingSlipApi api([String? onRow]) {
      final api = PackingSlipApi([
        slipRow('PS-1', 'row-1', 156),
        slipRow('PS-2', 'row-1', 12),
        slipRow('PS-2', 'row-2', 24),
      ], serials: 2);
      if (onRow != null) {
        for (final row in api.existingNote!['items'] as List) {
          (row as Map)['image'] = onRow;
        }
      }
      return api;
    }

    List<String?> urls(WidgetTester tester) => [
      for (final it in tester.widgetList<ItemThumbnail>(
        find.byType(ItemThumbnail),
      ))
        it.imageUrl,
    ];

    testWidgets('is the one the Item has now', (tester) async {
      final server = api('/files/old.jpg')..images['BELT'] = '/files/new.jpg';
      await _open(tester, server);
      expect(urls(tester), ['https://erp.example.com/files/new.jpg']);
      expect(server.imageReads, [
        ['BELT'],
      ]);
      // With the initials until it is loaded.
      expect(find.bySemanticsLabel(RegExp('Item Image')), findsOneWidget);
    });

    testWidgets('comes from the note when the Item cannot be read', (
      tester,
    ) async {
      await _open(tester, api('/files/old.jpg'));
      expect(urls(tester), ['https://erp.example.com/files/old.jpg']);
    });

    testWidgets('is initials without one, and a tap changes the quantity', (
      tester,
    ) async {
      await _open(tester, api());
      expect(urls(tester), [null]);
      expect(find.bySemanticsLabel(RegExp('Item Image')), findsNothing);
      await _tap(tester, find.byType(ItemThumbnail));
      expect(itemSheet.qtyController.text, '156');
      await closeSheet(tester);
    });

    testWidgets('opens large with a tap', (tester) async {
      await _open(tester, api('/files/old.jpg'));
      await _tap(tester, find.byType(ItemThumbnail));
      expect(find.byType(ItemImagePreview), findsOneWidget);
      expect(
        Get.find<PackingSlipFormController>().isItemSheetOpen.value,
        isFalse,
      );
    });

    testWidgets('takes the place of the quantity of an only item', (
      tester,
    ) async {
      await _open(tester, api());
      Finder inRows(String text) => find.descendant(
        of: find.ancestor(
          of: find.byType(ItemThumbnail),
          matching: find.byType(PackingRowShell),
        ),
        matching: find.text(text),
      );
      expect(_heading('Case 1', '156 Nos'), findsOneWidget);
      expect(inRows('156'), findsNothing);

      // Several items: the heading has their sum, each row its own.
      await _tapCase(tester, 'Case 2 · 36');
      expect(_heading('Case 2', '36'), findsOneWidget);
      expect(inRows('12'), findsOneWidget);
      expect(inRows('24'), findsOneWidget);
      // The sum stands out over them.
      double size(Finder text) => tester.widget<Text>(text).style!.fontSize!;
      final sum = find.descendant(
        of: _heading('Case 2', '36'),
        matching: find.text('36'),
      );
      expect(size(sum), greaterThan(size(inRows('24'))));
    });

    testWidgets('a submitted case has its quantities under the total', (
      tester,
    ) async {
      final server = api();
      server.rows = [
        for (final row in server.rows)
          slipRow(row.slip, row.dnDetail, row.qty, docstatus: 1),
      ];
      await _open(tester, server);
      await _tapCase(tester, 'Case 2 · 36');
      final total = find.descendant(
        of: _heading('Case 2', '36'),
        matching: find.text('36'),
      );
      expect(
        // With the unit, which the slip leaves out and the note has.
        tester
            .getTopRight(
              find.descendant(
                of: find.byType(PackingFigure).first,
                matching: find.text('Nos'),
              ),
            )
            .dx,
        tester.getTopRight(total).dx,
      );
    });

    testWidgets('of an item twice in a case, and left again', (tester) async {
      await _open(tester, api('/files/old.jpg'));
      await _tapCase(tester, 'Case 2 · 36');
      expect(urls(tester), hasLength(2));
      Get.back<void>();
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is asked for again after a failed read', (tester) async {
      final server = api();
      await _open(tester, server);
      expect(urls(tester), [null]);
      server.images['BELT'] = '/files/belt.jpg';
      await _tapCase(tester, 'Case 2 · 36');
      expect(urls(tester), everyElement(endsWith('/files/belt.jpg')));
    });

    testWidgets('is there without the Delivery Note', (tester) async {
      final server = api()
        ..existingNote = null
        ..images['BELT'] = '/files/belt.jpg';
      final form = await _open(tester, server);
      expect(form.linkedDeliveryNote.value, isNull);
      expect(urls(tester), ['https://erp.example.com/files/belt.jpg']);
    });

    testWidgets('leaves the unit of an only item in the heading', (
      tester,
    ) async {
      await _open(tester, api()..uom = 'Box');
      expect(_heading('Case 1', '156 Box'), findsOneWidget);
      await _tapCase(tester, 'Case 2 · 36');
      expect(_heading('Case 2', '36'), findsOneWidget);
      expect(find.text('Box'), findsNWidgets(2));
    });

    testWidgets('is read once, and for what only another case has', (
      tester,
    ) async {
      final server = api()
        ..codes['row-2'] = 'OLD'
        ..images['BELT'] = '/files/belt.jpg'
        ..images['OLD'] = '/files/old.jpg';
      await _open(tester, server);
      await _tapCase(tester, 'Case 2 · 36');
      expect(urls(tester), [
        'https://erp.example.com/files/belt.jpg',
        'https://erp.example.com/files/old.jpg',
      ]);
      await _tapCase(tester, 'Case 1 · 156');
      await _tapCase(tester, 'Case 2 · 36');
      expect(server.imageReads, [
        ['BELT'],
        ['OLD'],
      ]);
    });
  });

  testWidgets('the case that was opened is whole in the strip', (tester) async {
    final api = PackingSlipApi([
      for (var i = 1; i <= 6; i++) slipRow('PS-$i', 'row-1', 10),
    ], serials: 2);
    final form = await _open(tester, api);
    final strip = tester.getRect(
      find.descendant(
        of: find.byType(PackingSlipCaseStrip),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    for (final index in [1, 2, 3, 4, 5, 3, 0]) {
      await form.openCase(form.cases[index]);
      await settle(tester);
      final chip = tester.getRect(
        find.ancestor(
          of: _case('Case ${index + 1} · 10'),
          matching: find.byType(SelectableFilterChip),
        ),
      );
      expect(chip.left, greaterThanOrEqualTo(strip.left), reason: '$index');
      expect(chip.right, lessThanOrEqualTo(strip.right), reason: '$index');
    }
  });

  testWidgets('a case opened from the list is whole once the others are read', (
    tester,
  ) async {
    final api = PackingSlipApi([
      for (var i = 1; i <= 6; i++) slipRow('PS-$i', 'row-1', 10),
    ], serials: 2);
    // PS-1 opens first; the others stand before it in the strip.
    api.caseNos['PS-1'] = 7;
    api.gate = Completer();
    await _open(tester, api);
    expect(_case('Case 2 · 10'), findsNothing);
    api.gate!.complete();
    await settle(tester);
    expect(_case('Case 2 · 10'), findsOneWidget);
    final strip = tester.getRect(
      find.descendant(
        of: find.byType(PackingSlipCaseStrip),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    final chip = tester.getRect(
      find.ancestor(
        of: _case('Case 7 · 10'),
        matching: find.byType(SelectableFilterChip),
      ),
    );
    expect(chip.left, greaterThanOrEqualTo(strip.left));
    expect(chip.right, lessThanOrEqualTo(strip.right));
  });

  testWidgets('an empty case says nothing about linked items', (tester) async {
    final form = await _open(tester, _threeCases());
    expect(find.text('All items linked to Delivery Note'), findsOneWidget);
    await form.newCase();
    await settle(tester);
    expect(find.text('All items linked to Delivery Note'), findsNothing);
  });

  for (final layout in PackingSlipLayout.values) {
    for (final brightness in Brightness.values) {
      testWidgets('${layout.label} fits large text, ${brightness.name}', (
        tester,
      ) async {
        await openPackingSlip(
          tester,
          _threeCases(),
          layout: layout,
          brightness: brightness,
          textScale: 2,
          size: const Size(360, 740),
        );
        expect(tester.takeException(), isNull);
        final inTabs = layout == PackingSlipLayout.tabs;
        if (inTabs) await _tap(tester, find.text('Items'));
        final list = inTabs
            ? find.byType(ListView)
            : find.byType(CustomScrollView);
        await tester.drag(list, const Offset(0, -900));
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.drag(list, const Offset(0, -2000));
        await settle(tester);
        expect(find.text('End of list'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
