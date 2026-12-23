import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';import 'package:multimax/main.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_total_qty_bar.dart';

PackingSlip _slip(List<num?> quantities, {int docstatus = 0}) =>
    PackingSlip.fromJson({
      'name': 'MAT-PAC-0001',
      'delivery_note': 'MAT-DN-0001',
      'docstatus': docstatus,
      'items': [
        for (final (i, qty) in quantities.indexed)
          {'name': 'row-$i', 'item_code': 'ITEM-$i', 'qty': qty},
      ],
    });

void main() {
  group('PackingSlip.totalQty', () {
    test('sums the rows, whole or fractional', () {
      expect(_slip([48, 48, 48]).totalQty, 144);
      expect(_slip([48, 1.5, null]).totalQty, 49.5);
    });

    test('is zero without rows', () {
      expect(_slip([]).totalQty, 0);
      expect(PackingSlip.fromJson({'name': 'LIST-ROW'}).totalQty, 0);
    });

    test('follows an unsaved row change', () {
      final slip = _slip([48, 48]);
      expect(slip.copyWith(items: [slip.items.first]).totalQty, 48);
    });
  });

  testWidgets('bar makes room for the keyboard', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(viewInsets: EdgeInsets.only(bottom: 290)),
        child: Scaffold(
          resizeToAvoidBottomInset: false, // as the form
          body: PackingSlipTotalQtyBar(slip: _slip([48])),
        ),
      ),
    ));
    expect(find.text('Total Qty'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('bar shows the total of this slip (${brightness.name})',
        (tester) async {
      Future<void> pump(PackingSlip slip) => tester.pumpWidget(MaterialApp(
            theme: buildAppTheme(AppScheme.of(brightness), brightness),
            home: MediaQuery(
              data: const MediaQueryData(padding: EdgeInsets.only(bottom: 34)),
              child: Scaffold(
                body: Column(children: [
                  const Spacer(),
                  PackingSlipTotalQtyBar(slip: slip),
                ]),
              ),
            ),
          ));

      await pump(_slip([48, 48, 48]));
      expect(find.text('Total Qty'), findsOneWidget);
      expect(find.text('In this packing slip'), findsOneWidget);
      final draftBottom = tester.getBottomLeft(find.text('144')).dy;

      // Submitted: nothing is below the bar, so it clears the navigation bar.
      await pump(_slip([48, 1.5], docstatus: 1));
      expect(find.text('49.50'), findsOneWidget);
      expect(tester.getBottomLeft(find.text('49.50')).dy, draftBottom - 34);
    });
  }
}
