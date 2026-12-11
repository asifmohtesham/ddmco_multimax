import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_binding.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_screen.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';

class _UnusedApiProvider extends Fake implements ApiProvider {}

const _row = <String, dynamic>{
  'idx': 1,
  'item_name': 'BELTS CASUAL PSTG',
  'ref_code': 'RC-77',
  'qty': 4,
  'uom': 'Doz',
  'rate_uom': 'Doz',
  'rate': 100,
  'conversion_factor': 12,
  'stock_uom': 'Nos',
  'stock_qty': 48,
  'stock_uom_rate': 8.333333,
  'amount': 400,
};

class _FakePosUploadProvider extends PosUploadProvider {
  @override
  Future<Response> getPosUpload(String name) async => Response(
    requestOptions: RequestOptions(path: ''),
    statusCode: 200,
    data: {
      'data': {
        'name': name,
        'status': 'In Progress',
        'items': [_row],
      },
    },
  );

  @override
  Future<bool> canWrite(String name) async => true;

  @override
  Future<List<WorkflowAction>> getDeliveryActions(String name) async => [];

  @override
  Future<Map<String, dynamic>?> getDeliveryDocinfo(String name) async => null;

  @override
  Future<bool> canWriteStatusField(Set<String> userRoles) async => true;
}

class _OfflinePosUploadFormController extends PosUploadFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

void main() {
  test('the picker lists the child table fields in the DocType order', () {
    expect(posUploadItemFields.fields.map((field) => field.key), [
      'item_name',
      'ref_code',
      'qty',
      'uom',
      'rate_uom',
      'rate',
      'conversion_factor',
      'stock_uom',
      'stock_qty',
      'stock_uom_rate',
      'amount',
    ]);
    expect(posUploadItemFields.field('item_name')!.locked, isTrue);
    expect(
      [
        for (final field in posUploadItemFields.fields)
          if (field.defaultVisible && !field.locked) field.key,
      ],
      ['rate_uom', 'rate', 'stock_qty', 'amount'],
    );
  });

  test('each field shows its own value, a dash when the site has none', () {
    final item = PosUploadItem.fromJson(_row);
    expect(
      {
        for (final key in posUploadItemStatKeys)
          key: posUploadItemFieldValue(key, item),
      },
      {
        'ref_code': 'RC-77',
        'qty': '4',
        'uom': 'Doz',
        'rate_uom': 'Doz',
        'rate': '100.00',
        'conversion_factor': '12',
        'stock_uom': 'Nos',
        'stock_qty': '48',
        'stock_uom_rate': '8.333333',
        'amount': '400.00',
      },
    );

    final older = PosUploadItem.fromJson(const {
      'idx': 1,
      'item_name': 'OLD ROW',
      'quantity': 48,
      'rate': 100,
      'amount': 400,
    });
    expect(posUploadItemFieldValue('stock_qty', older), '48');
    for (final key in ['qty', 'uom', 'rate_uom', 'stock_uom', 'ref_code']) {
      expect(posUploadItemFieldValue(key, older), '—', reason: key);
    }
  });

  test('a saved order goes first, unknown fields keep their place after', () {
    const keys = ['a', 'b', 'c', 'd'];
    expect(orderFields(keys, defaultFieldsLayout), keys);
    expect(orderFields(keys, (order: const ['c', 'gone', 'a'], columns: 0)), [
      'c',
      'a',
      'b',
      'd',
    ]);
  });

  group('item card', () {
    setUp(() {
      Get.testMode = true;
      Get.put<ApiProvider>(_UnusedApiProvider());
    });
    tearDown(Get.reset);

    // The test font is far wider than the app's: 800 px keeps the four
    // default fields on one line, as they are on a phone.
    Future<void> pumpItems(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        GetMaterialApp(
          home: const Scaffold(),
          getPages: [
            GetPage(
              name: '/pos-upload-form',
              page: () => const PosUploadFormScreen(),
              binding: PosUploadFormBinding(),
            ),
          ],
        ),
      );
      Get.put<PosUploadProvider>(_FakePosUploadProvider());
      Get.lazyPut<PosUploadFormController>(_OfflinePosUploadFormController.new);
      Get.toNamed<void>(
        '/pos-upload-form',
        arguments: {'name': 'KA-2026-04085', 'mode': 'edit'},
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Items'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the default fields under the DocType labels', (
      tester,
    ) async {
      await pumpItems(tester);

      expect(find.text('BELTS CASUAL PSTG'), findsOneWidget);
      for (final label in ['Rate UOM', 'Rate', 'Qty in Stock UOM', 'Amount']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final label in ['Ref Code', 'Quantity', 'Stock UOM']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      // Child-table order, left to right.
      final x = [
        for (final label in ['Rate UOM', 'Rate', 'Qty in Stock UOM', 'Amount'])
          tester.getTopLeft(find.text(label)).dx,
      ];
      expect(x, [...x]..sort());
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Fields picker adds and removes card fields', (
      tester,
    ) async {
      await pumpItems(tester);

      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      expect(find.text('POS Upload Item'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ref_code')));
      await tester.tap(find.byKey(const ValueKey('rate')));
      await tester.pumpAndSettle();
      // The name is the card title: its tile cannot be switched off.
      final name = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('item_name')),
      );
      expect(name.value, isTrue);
      expect(name.onChanged, isNull);

      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();

      expect(find.text('Ref Code'), findsOneWidget);
      expect(find.text('RC-77'), findsOneWidget);
      expect(find.text('Rate'), findsNothing);
      expect(find.text('100.00'), findsNothing);
      expect(find.text('Qty in Stock UOM'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    double left(WidgetTester tester, String label) =>
        tester.getTopLeft(find.text(label)).dx;
    double top(WidgetTester tester, String label) =>
        tester.getTopLeft(find.text(label)).dy;

    testWidgets('the picker sets the number of columns on the card', (
      tester,
    ) async {
      await pumpItems(tester);
      expect(top(tester, 'Rate UOM'), top(tester, 'Amount'));

      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      Finder choice(String label) => find.descendant(
        of: find.byKey(const ValueKey('fields-columns')),
        matching: find.text(label),
      );
      for (final label in ['Auto', '1', '2', '3', '4']) {
        expect(choice(label), findsOneWidget, reason: label);
      }
      await tester.tap(choice('2'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();

      // Two to a line, the second line under the first.
      expect(top(tester, 'Rate UOM'), top(tester, 'Rate'));
      expect(top(tester, 'Qty in Stock UOM'), top(tester, 'Amount'));
      expect(top(tester, 'Qty in Stock UOM'), greaterThan(top(tester, 'Rate')));
      expect(left(tester, 'Qty in Stock UOM'), left(tester, 'Rate UOM'));
      expect(left(tester, 'Amount'), left(tester, 'Rate'));

      // Reset to defaults returns to as many as fit.
      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();
      expect(top(tester, 'Rate UOM'), top(tester, 'Amount'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('dragging a handle in the picker reorders the card', (
      tester,
    ) async {
      await pumpItems(tester);
      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();

      // Item Name is the card title: it has no handle.
      expect(find.byKey(const ValueKey(('handle', 'item_name'))), findsNothing);
      // Rate UOM is third among the movable fields; drag it above Ref Code.
      await tester.drag(
        find.byKey(const ValueKey(('handle', 'rate_uom'))),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(
        Get.find<PosUploadFormController>().itemLayout.layout.value.order.first,
        'rate_uom',
      );
      final tiles = [
        for (final key in ['rate_uom', 'ref_code', 'qty', 'uom'])
          tester.getTopLeft(find.byKey(ValueKey(key))).dy,
      ];
      expect(tiles, [...tiles]..sort());

      // Move Amount to the front through the layout, as the handle would.
      final layout = Get.find<PosUploadFormController>().itemLayout;
      layout.setOrder([
        'amount',
        ...layout.layout.value.order.where((key) => key != 'amount'),
      ]);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();

      final x = [
        for (final label in ['Amount', 'Rate UOM', 'Rate', 'Qty in Stock UOM'])
          left(tester, label),
      ];
      expect(x, [...x]..sort());
      expect(tester.takeException(), isNull);
    });

    testWidgets('every field fits in four columns on a narrow phone', (
      tester,
    ) async {
      await pumpItems(tester);
      final controller = Get.find<PosUploadFormController>();
      for (final key in posUploadItemStatKeys) {
        await controller.itemFields.setVisible(key, true);
      }
      controller.itemLayout.setColumns(4);
      tester.view.physicalSize = const Size(320, 1400);
      await tester.pumpAndSettle();

      for (final key in posUploadItemStatKeys) {
        expect(find.text(posUploadItemLabels[key]!), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('all fields wrap on a narrow phone without overflow', (
      tester,
    ) async {
      await pumpItems(tester);
      final fields = Get.find<PosUploadFormController>().itemFields;
      for (final key in posUploadItemStatKeys) {
        await fields.setVisible(key, true);
      }
      tester.view.physicalSize = const Size(320, 1000);
      await tester.pumpAndSettle();

      for (final key in posUploadItemStatKeys) {
        expect(find.text(posUploadItemLabels[key]!), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
