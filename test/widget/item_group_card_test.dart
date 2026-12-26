import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/shared/pos_upload/item_group_card.dart';

/// Pumps an [ItemGroupCard] inside a minimal MaterialApp scaffold so the
/// chip Wrap is laid out and queryable.
Future<void> _pumpCard(
  WidgetTester tester, {
  double totalQty = 360,
  double scannedQty = 0,
  double? posUploadQty,
  String totalQtyLabel = 'Required',
  String scannedQtyLabel = 'Scanned',
  String posUploadQtyLabel = 'POS Upload Qty',
  String unit = 'pcs',
  String? rateUnit,
  String? openStatus,
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ItemGroupCard(
            isExpanded: false,
            serialNo: 4,
            itemName: 'BELTS CASUAL 40MM',
            rate: 0.0,
            totalQty: totalQty,
            scannedQty: scannedQty,
            posUploadQty: posUploadQty,
            posUploadQtyLabel: posUploadQtyLabel,
            totalQtyLabel: totalQtyLabel,
            scannedQtyLabel: scannedQtyLabel,
            unit: unit,
            rateUnit: rateUnit,
            openStatus: openStatus,
            onToggle: () {},
            children: const [],
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('ItemGroupCard status', () {
    for (final (brightness, ink) in [
      (Brightness.light, AppColors.orange700),
      (Brightness.dark, AppColors.orange300),
    ]) {
      testWidgets('a full line with something open, ${brightness.name}', (
        tester,
      ) async {
        await _pumpCard(
          tester,
          scannedQty: 360,
          openStatus: 'Check Buckles',
          brightness: brightness,
        );
        expect(find.text('Completed'), findsNothing);
        expect(find.text('100%'), findsOneWidget);
        final label = tester.widget<Text>(find.text('Check Buckles'));
        expect(label.style?.color, ink);
      });
    }

    testWidgets('a short line stays Pending', (tester) async {
      await _pumpCard(tester, scannedQty: 100, openStatus: 'Check Buckles');
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Check Buckles'), findsNothing);
    });

    testWidgets('a full line with nothing open is Completed', (tester) async {
      await _pumpCard(tester, scannedQty: 360);
      expect(find.text('Completed'), findsOneWidget);
    });
  });

  group('ItemGroupCard POS Upload Qty chip', () {
    testWidgets('renders the POS Upload Qty chip with value when provided',
        (tester) async {
      await _pumpCard(tester, posUploadQty: 480);

      expect(find.text('POS Upload Qty'), findsOneWidget);
      expect(find.text('480 pcs'), findsOneWidget);
    });

    testWidgets('hides the POS Upload Qty chip when null', (tester) async {
      await _pumpCard(tester, posUploadQty: null);

      expect(find.text('POS Upload Qty'), findsNothing);
    });

    testWidgets('shows the three abbreviated funnel chips with caller labels',
        (tester) async {
      await _pumpCard(
        tester,
        posUploadQty: 480,
        totalQty: 360,
        scannedQty: 12,
        posUploadQtyLabel: 'POS Qty',
        totalQtyLabel: 'DN Qty',
        scannedQtyLabel: 'PS Qty',
      );

      expect(find.text('POS Qty'), findsOneWidget);
      expect(find.text('DN Qty'), findsOneWidget);
      expect(find.text('PS Qty'), findsOneWidget);
    });

    testWidgets('uses the document unit on qty chips', (tester) async {
      await _pumpCard(
        tester,
        posUploadQty: 480,
        totalQty: 360,
        scannedQty: 0,
        unit: 'Nos',
      );

      expect(find.text('480 Nos'), findsOneWidget);
      expect(find.text('360 Nos'), findsOneWidget);
      expect(find.text('0 Nos'), findsOneWidget);
    });

    testWidgets('names the rate unit only when one is given', (tester) async {
      await _pumpCard(tester, unit: 'Nos');
      expect(find.text('0.00'), findsOneWidget);

      await _pumpCard(tester, unit: 'Nos', rateUnit: 'Doz');
      expect(find.text('0.00 / Doz'), findsOneWidget);
    });
  });
}
