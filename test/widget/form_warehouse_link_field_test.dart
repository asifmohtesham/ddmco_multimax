import 'package:dio/dio.dart';
// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_binding.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_controller.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_screen.dart';
import 'package:multimax/app/modules/global_widgets/link_field_widget.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';
import 'package:multimax/app/modules/purchase_receipt/form/purchase_receipt_form_binding.dart';
import 'package:multimax/app/modules/purchase_receipt/form/purchase_receipt_form_controller.dart';
import 'package:multimax/app/modules/purchase_receipt/form/purchase_receipt_form_screen.dart';

import '../support/delivery_note_fixture.dart';

class _ReceiptApi extends FakeDeliveryNoteApi {
  Map<String, dynamic> receipt = {};

  @override
  Future<Response> getPurchaseReceipt(String name) async => Response(
    requestOptions: RequestOptions(),
    statusCode: 200,
    data: {'data': receipt},
  );
}

final _field = find.byWidgetPredicate(
  (widget) =>
      widget is LinkFieldWidget && widget.labelText.endsWith('Warehouse'),
);
final _sheet = find.byType(LinkSearchSheet);
final _clear = find.descendant(of: _field, matching: find.byTooltip('Clear'));

String _shown(WidgetTester tester) =>
    tester.widget<LinkFieldWidget>(_field).controller.text;

Finder _choice(String name) => find.descendant(
  of: _sheet,
  matching: find.widgetWithText(ListTile, name),
);

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(
    find.descendant(of: _sheet, matching: find.byType(TextField)),
    query,
  );
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump();
}

Future<void> _open(
  WidgetTester tester,
  Bindings binding,
  Widget Function() page,
) async {
  await tester.pumpWidget(
    GetMaterialApp(
      home: const SizedBox.shrink(),
      getPages: [GetPage(name: '/form', binding: binding, page: page)],
    ),
  );
  Get.toNamed('/form', arguments: {'name': 'DOC-001', 'mode': 'edit'});
  await tester.pumpAndSettle();
  await tester.ensureVisible(_field);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(Get.reset);

  group('Delivery Note Set Source Warehouse', () {
    late FakeDeliveryNoteApi api;

    Future<DeliveryNoteFormController> open(
      WidgetTester tester, {
      int docstatus = 0,
    }) async {
      api = registerDeliveryNoteTestServices()
        ..warehouses = ['WH-Pick', 'WH-Other']
        ..existingNote = {
          'name': 'DOC-001',
          'posting_date': '2026-12-29',
          'docstatus': docstatus,
          'status': docstatus == 0 ? 'Draft' : 'To Bill',
          // A warehouse outside the loaded choices, as a disabled one is.
          'set_warehouse': 'WH-Saved',
          'items': [
            {
              'name': 'row-1',
              'item_code': 'ITEM-1',
              'qty': 1,
              'rate': 0,
              'warehouse': 'WH-Pick',
              'rack': 'RACK-PICK',
            },
          ],
        };
      await _open(
        tester,
        DeliveryNoteFormBinding(),
        () => const DeliveryNoteFormScreen(),
      );
      expect(_shown(tester), 'WH-Saved');
      return Get.find<DeliveryNoteFormController>();
    }

    testWidgets('searches the loaded warehouses and saves the pick', (
      tester,
    ) async {
      final controller = await open(tester);
      await tester.tap(_field);
      await tester.pumpAndSettle();
      for (final name in ['WH-Pick', 'WH-Other', 'WH-Saved']) {
        expect(_choice(name), findsOneWidget);
      }
      await _search(tester, 'pick');
      expect(_choice('WH-Other'), findsNothing);
      await tester.tap(_choice('WH-Pick'));
      await tester.pumpAndSettle();

      expect(_sheet, findsNothing);
      expect(_shown(tester), 'WH-Pick');
      expect(controller.setWarehouse.value, 'WH-Pick');
      await tester.pump(deliveryNoteAutoSaveDelay);
      await tester.pump(const Duration(seconds: 3));
      expect(api.updates.single['set_warehouse'], 'WH-Pick');
    });

    testWidgets('clearing leaves no default warehouse', (tester) async {
      final controller = await open(tester);
      await tester.tap(_clear);
      await tester.pumpAndSettle();

      expect(_sheet, findsNothing);
      expect(_shown(tester), isEmpty);
      expect(_clear, findsNothing);
      expect(controller.setWarehouse.value, '');
      expect(
        controller.warehouseWarning.value,
        'Default warehouse cleared. Existing item rows keep their warehouses.',
      );
      await tester.pump(deliveryNoteAutoSaveDelay);
      await tester.pump(const Duration(seconds: 3));
      expect(api.updates.single['set_warehouse'], '');
    });

    testWidgets('cannot be changed while the note is saving', (tester) async {
      final controller = await open(tester);
      controller.isSaving.value = true;
      await tester.pump();
      expect(tester.widget<LinkFieldWidget>(_field).isReadOnly, isTrue);
      expect(_clear, findsNothing);
      controller.isSaving.value = false;
      await tester.pump();
      expect(_clear, findsOneWidget);
    });

    testWidgets('is read-only on a submitted note', (tester) async {
      await open(tester, docstatus: 1);
      expect(_clear, findsNothing);
      await tester.tap(_field);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });
  });

  group('Purchase Receipt Set Accepted Warehouse', () {
    late _ReceiptApi api;

    Future<PurchaseReceiptFormController> open(
      WidgetTester tester, {
      int docstatus = 0,
    }) async {
      registerDeliveryNoteTestServices();
      api = _ReceiptApi()
        ..warehouses = ['WH-Pick', 'WH-Other']
        ..receipt = {
          'name': 'DOC-001',
          'supplier': 'Supplier',
          'posting_date': '2026-12-29',
          'posting_time': '10:00:00',
          'docstatus': docstatus,
          'status': docstatus == 0 ? 'Draft' : 'To Bill',
          'set_warehouse': 'WH-Other',
        };
      await Get.delete<ApiProvider>(force: true);
      Get.put<ApiProvider>(api, permanent: true);
      await _open(
        tester,
        PurchaseReceiptFormBinding(),
        () => const PurchaseReceiptFormScreen(),
      );
      expect(_shown(tester), 'WH-Other');
      return Get.find<PurchaseReceiptFormController>();
    }

    testWidgets('searches the loaded warehouses and saves the pick', (
      tester,
    ) async {
      final controller = await open(tester);
      // It never had an empty choice, so it offers no clear button.
      expect(_clear, findsNothing);
      await tester.tap(_field);
      await tester.pumpAndSettle();
      await _search(tester, 'PICK');
      expect(_choice('WH-Other'), findsNothing);
      await tester.tap(_choice('WH-Pick'));
      await tester.pumpAndSettle();

      expect(_shown(tester), 'WH-Pick');
      expect(controller.setWarehouse.value, 'WH-Pick');
      expect(controller.isDirty.value, isTrue);
      await tester.pump(deliveryNoteAutoSaveDelay);
      await tester.pump(const Duration(seconds: 3));
      expect(api.updates.first['set_warehouse'], 'WH-Pick');
    });

    testWidgets('is read-only on a submitted receipt', (tester) async {
      await open(tester, docstatus: 1);
      await tester.tap(_field);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });
  });

  testWidgets('a Link field clears on x and opens its picker elsewhere', (
    tester,
  ) async {
    final text = TextEditingController(text: 'PO-1');
    addTearDown(text.dispose);
    var cleared = 0;
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LinkFieldWidget(
            controller: text,
            labelText: 'Purchase Order',
            hintText: 'Link PO',
            prefixIcon: Icons.receipt_long_outlined,
            onTap: () => opened++,
            onClear: () => cleared++,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Clear'));
    expect((cleared, opened), (1, 0));
    // The field takes these taps for its inner text field.
    await tester.tap(find.byIcon(Icons.arrow_drop_down), warnIfMissed: false);
    await tester.tap(find.text('PO-1'), warnIfMissed: false);
    expect((cleared, opened), (1, 2));
  });
}
