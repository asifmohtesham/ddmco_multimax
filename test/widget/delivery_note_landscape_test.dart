import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_binding.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_controller.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_screen.dart';
import 'package:multimax/app/modules/global_widgets/barcode_input_widget.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';
import 'package:multimax/main.dart';

import '../support/delivery_note_fixture.dart';

// Made-up order: 108 of 822 are on the draft note, nothing is packed.
const _note = {
  'name': 'DN-1',
  'docstatus': 0,
  'status': 'Draft',
  'is_return': 0,
  'po_no': 'KA-1',
  'posting_date': '2026-12-24',
  'modified': '2026-12-24 15:00:00',
  'items': [
    {
      'name': 'r1',
      'item_code': 'r1',
      'item_name': 'Wallet',
      'item_group': 'Wallets',
      'custom_invoice_serial_number': '1',
      'qty': 108,
      'uom': 'Nos',
      'stock_uom': 'Nos',
      'stock_qty': 108,
      'conversion_factor': 1,
      'packed_qty': 0,
    },
  ],
};
const _upload = {
  'name': 'KA-1',
  'status': 'In Progress',
  'creation': '2026-12-24 14:08:00',
  'modified': '2026-12-24 14:08:00',
  'date': '2026-12-24',
  'items': [
    {
      'name': 'p1',
      'idx': 1,
      'item_name': 'Wallet',
      'quantity': 822,
      'stock_qty': 822,
      'stock_uom': 'Nos',
      'uom': 'Nos',
      'conversion_factor': 1,
      'rate': 1,
    },
  ],
};

class _Offline extends DeliveryNoteFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

void main() {
  const stages = [
    'Pending',
    'Delivery Note',
    'Packing',
    'To Deliver',
    'Out for Delivery',
    'Delivered',
    'Completed',
  ];
  const phone = Size(856, 384);

  setUpAll(() async {
    // The real letters: whether a name fits depends on them.
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('lib/assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
  });
  setUp(() {
    Get.testMode = true;
    registerDeliveryNoteTestServices()
      ..existingNote = _note
      ..posUpload = _upload;
  });
  tearDown(Get.reset);

  void screen(WidgetTester tester, Size size, double left, double right) {
    tester.view.physicalSize = size;
    tester.view.padding = FakeViewPadding(top: 24, left: left, right: right);
  }

  Future<void> open(
    WidgetTester tester, {
    required Size size,
    double left = 0,
    double right = 0,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    screen(tester, size, left, right);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: brightness == Brightness.dark
            ? buildAppTheme(AppScheme.dark, Brightness.dark)
            : buildAppTheme(AppScheme.light, Brightness.light),
        home: const Scaffold(),
        getPages: [
          GetPage(
            name: '/note',
            page: () => const DeliveryNoteFormScreen(),
            binding: DeliveryNoteFormBinding(),
          ),
        ],
      ),
    );
    Get.lazyPut<DeliveryNoteFormController>(_Offline.new);
    Get.toNamed<void>('/note', arguments: {'name': 'DN-1', 'mode': 'view'});
    await tester.pumpAndSettle();
  }

  Future<void> openItems(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(Tab, 'Items'));
    await tester.pumpAndSettle();
  }

  Finder inCard(String text) => find.descendant(
    of: find.byType(OrderProgressCard),
    matching: find.text(text),
  );

  for (final brightness in Brightness.values) {
    testWidgets('names every stage without scrolling, ${brightness.name}', (
      tester,
    ) async {
      await open(tester, size: phone, right: 48, brightness: brightness);
      await openItems(tester);
      final scanner = tester.getRect(find.byType(BarcodeInputWidget));
      for (final name in stages) {
        expect(inCard(name), findsOneWidget, reason: name);
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(of: inCard(name), matching: find.byType(RichText)),
        );
        expect(
          text.size.width,
          greaterThanOrEqualTo(text.getMinIntrinsicWidth(double.infinity)),
          reason: name,
        );
        expect(
          tester.getRect(inCard(name)).bottom,
          lessThanOrEqualTo(scanner.top),
          reason: '$name is above the scan field',
        );
      }
      expect(inCard('In Progress · 13%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a warning leaves room on a phone on its side', (tester) async {
    await open(tester, size: phone, right: 48);
    await openItems(tester);
    Get.find<DeliveryNoteFormController>().warehouseWarning.value =
        'The rack is in another warehouse.';
    await tester.pumpAndSettle();
    expect(find.text('The rack is in another warehouse.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (left, right) in [(0.0, 48.0), (48.0, 0.0), (32.0, 48.0)]) {
    testWidgets('nothing is under the sides, $left and $right', (tester) async {
      await open(tester, size: phone, left: left, right: right);
      void expectClear() {
        final shown = find.byWidgetPredicate(
          (widget) =>
              widget is RichText ||
              widget is ProgressBar ||
              widget is IconButton ||
              widget is TextField,
        );
        expect(shown, findsWidgets);
        for (final element in shown.evaluate()) {
          final box = element.renderObject! as RenderBox;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          expect(rect.left, greaterThanOrEqualTo(left), reason: '$element');
          expect(
            rect.right,
            lessThanOrEqualTo(phone.width - right + .01),
            reason: '$element',
          );
        }
      }

      expectClear();
      await openItems(tester);
      expectClear();
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();
      expectClear();
      // The colours go on to the edges.
      final header = find.descendant(
        of: find.byType(DocTypeFormHeader),
        matching: find.byType(Material),
      );
      for (final surface in [header.first, find.byType(BarcodeInputWidget)]) {
        expect(tester.getRect(surface).left, 0);
        expect(tester.getRect(surface).right, phone.width);
      }
    });
  }

  testWidgets('turning the phone changes the card and the header', (
    tester,
  ) async {
    await open(tester, size: phone.flipped);
    double tabs() => tester.getTopLeft(find.byType(TabBar)).dy;
    final portraitTabs = tabs();
    expect(portraitTabs, 24 + DocTypeFormHeader.expandedHeight);
    await openItems(tester);
    expect(find.byType(OrderStepper), findsNothing);
    expect(find.byType(OrderTrack), findsOneWidget);

    screen(tester, phone, 0, 48);
    await tester.pumpAndSettle();
    expect(find.byType(OrderStepper), findsOneWidget);
    expect(tabs(), 24 + DocTypeFormHeader.collapsedHeight);

    screen(tester, phone.flipped, 0, 0);
    await tester.pumpAndSettle();
    expect(find.byType(OrderStepper), findsNothing);
    expect(tabs(), portraitTabs);
    expect(tester.takeException(), isNull);
  });
}
