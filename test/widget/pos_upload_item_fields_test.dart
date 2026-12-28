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
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_line_detail.dart';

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

/// The row the fake provider serves; a test may swap it.
Map<String, dynamic> _served = _row;

class _FakePosUploadProvider extends PosUploadProvider {
  @override
  Future<Response> getPosUpload(String name) async => Response(
    requestOptions: RequestOptions(path: ''),
    statusCode: 200,
    data: {
      'data': {
        'name': name,
        'status': 'In Progress',
        'items': [_served],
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
      ['qty', 'rate', 'stock_qty', 'amount'],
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
    expect(
      orderFields(keys, (
        order: const ["c", "gone", "a"],
        columns: 0,
        cells: const {},
      )),
      ['c', 'a', 'b', 'd'],
    );
  });

  group('item card', () {
    setUp(() {
      Get.testMode = true;
      _served = _row;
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
      // A tap opens the line.
      await tester.tap(find.text('BELTS CASUAL PSTG'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the default fields under the DocType labels', (
      tester,
    ) async {
      await pumpItems(tester);

      expect(find.text('BELTS CASUAL PSTG'), findsOneWidget);
      // Ref Code is the subtitle: under the name, without a label.
      final subtitle = find.byKey(
        const ValueKey(('nested', 'item_name', 'ref_code')),
      );
      expect(
        find.descendant(of: subtitle, matching: find.text('RC-77')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(subtitle).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.text('BELTS CASUAL PSTG')).dy,
        ),
      );
      for (final label in ['Quantity', 'Qty in Stock UOM', 'Rate', 'Amount']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final label in ['Ref Code', 'UOM', 'Stock UOM', 'Rate UOM']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      // The layout's order, left to right.
      final x = [
        for (final label in ['Quantity', 'Qty in Stock UOM', 'Rate', 'Amount'])
          tester.getTopLeft(find.text(label)).dx,
      ];
      expect(x, [...x]..sort());
      // Each unit sits beside its value, without a cell of its own.
      for (final (owner, unit, value, text) in [
        ('qty', 'uom', '4', 'Doz'),
        ('stock_qty', 'stock_uom', '48', 'Nos'),
        ('rate', 'rate_uom', '100.00', 'Doz'),
      ]) {
        final nested = find.byKey(ValueKey(('nested', owner, unit)));
        expect(
          find.descendant(of: nested, matching: find.text(text)),
          findsOneWidget,
          reason: owner,
        );
        expect(
          tester.getTopLeft(nested).dx,
          greaterThan(
            tester
                .getTopRight(
                  find.descendant(
                    of: find.byType(PosUploadLineDetail),
                    matching: find.text(value),
                  ),
                )
                .dx,
          ),
          reason: owner,
        );
      }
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
      // Once as the subtitle, once in its own cell.
      expect(find.text('RC-77'), findsNWidgets(2));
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
      expect(top(tester, 'Quantity'), top(tester, 'Amount'));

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
      expect(top(tester, 'Quantity'), top(tester, 'Qty in Stock UOM'));
      expect(top(tester, 'Rate'), top(tester, 'Amount'));
      expect(top(tester, 'Rate'), greaterThan(top(tester, 'Quantity')));
      expect(left(tester, 'Rate'), left(tester, 'Quantity'));
      expect(left(tester, 'Amount'), left(tester, 'Qty in Stock UOM'));

      // Reset to defaults returns to as many as fit.
      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();
      expect(top(tester, 'Quantity'), top(tester, 'Amount'));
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
      // UOM is third among the movable fields; drag it above Ref Code.
      await tester.drag(
        find.byKey(const ValueKey(('handle', 'uom'))),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(
        Get.find<PosUploadFormController>().itemLayout.layout.value.order.first,
        'uom',
      );
      final tiles = [
        for (final key in ['uom', 'ref_code', 'qty', 'stock_qty'])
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
        for (final label in ['Amount', 'Quantity', 'Qty in Stock UOM', 'Rate'])
          left(tester, label),
      ];
      expect(x, [...x]..sort());
      expect(tester.takeException(), isNull);
    });

    testWidgets('the picker nests a field in another field\'s cell', (
      tester,
    ) async {
      await pumpItems(tester);
      final layout = Get.find<PosUploadFormController>().itemLayout;
      Finder nestedText(String owner, String key) =>
          find.byKey(ValueKey(('nested', owner, key)));

      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      // The settings open under the field; the title has no width or
      // condition of its own.
      await tester.tap(find.byKey(const ValueKey(('settings', 'item_name'))));
      await tester.pumpAndSettle();
      expect(find.text('Nested fields'), findsOneWidget);
      expect(find.byKey(const ValueKey(('direction', 'item_name'))), findsOne);
      expect(find.byKey(const ValueKey(('width', 'item_name'))), findsNothing);
      expect(
        find.byKey(const ValueKey(('show-when', 'item_name'))),
        findsNothing,
      );

      // Ref Code starts nested as the subtitle; take it out and put it back.
      await tester.tap(
        find.byKey(const ValueKey(('nested-remove', 'item_name', 'ref_code'))),
      );
      await tester.pumpAndSettle();
      expect(cellOf(layout.layout.value, 'item_name').nested, isEmpty);
      await tester.tap(find.byKey(const ValueKey(('add-nested', 'item_name'))));
      await tester.pumpAndSettle();
      // A field cannot be nested in itself.
      expect(
        find.byKey(const ValueKey(('nest', 'item_name', 'item_name'))),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey(('nest', 'item_name', 'ref_code'))),
      );
      await tester.pumpAndSettle();
      expect(cellOf(layout.layout.value, 'item_name').nested, [
        (key: 'ref_code', style: NestedStyle.secondary, label: false),
      ]);

      // Show its label, then nest a second field and move it first.
      await tester.tap(
        find.byKey(const ValueKey(('nested-label', 'item_name', 'ref_code'))),
      );
      await tester.pumpAndSettle();
      expect(
        cellOf(layout.layout.value, 'item_name').nested.single.label,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey(('add-nested', 'item_name'))));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey(('nest', 'item_name', 'uom'))),
      );
      await tester.pumpAndSettle();
      // Stepwise, as a finger moves: one jump ends before the list reacts.
      final drag = await tester.startGesture(
        tester.getCenter(
          find.byKey(const ValueKey(('nested-handle', 'item_name', 'uom'))),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      for (var step = 0; step < 8; step++) {
        await drag.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(
        [
          for (final entry in cellOf(layout.layout.value, 'item_name').nested)
            entry.key,
        ],
        ['uom', 'ref_code'],
      );
      await tester.tap(
        find.byKey(const ValueKey(('nested-remove', 'item_name', 'uom'))),
      );
      await tester.pumpAndSettle();
      // The settings of the fields below are reachable too.
      await tester.tap(find.byKey(const ValueKey(('settings', 'item_name'))));
      await tester.pumpAndSettle();
      expect(find.text('Nested fields'), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey(('settings', 'rate'))),
      );
      await tester.tap(find.byKey(const ValueKey(('settings', 'rate'))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(('width', 'rate'))), findsOne);
      expect(find.byKey(const ValueKey(('show-when', 'rate'))), findsOne);
      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();

      // Vertical: under the title, with its label.
      final title = find.text('BELTS CASUAL PSTG');
      final nested = nestedText('item_name', 'ref_code');
      expect(
        find.descendant(
          of: nested,
          matching: find.textContaining('Ref Code: RC-77', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(nested).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(title).dy),
      );
      expect(tester.getTopLeft(nested).dx, tester.getTopLeft(title).dx);

      // Horizontal: beside it.
      layout.setCell(
        'item_name',
        cellOf(layout.layout.value, 'item_name').copyWith(horizontal: true),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(nested).dx,
        greaterThan(tester.getTopRight(title).dx),
      );
      expect(
        tester.getCenter(nested).dy,
        closeTo(tester.getCenter(title).dy, 1),
      );

      // A stat cell nests the same way; a nested field need not be ticked.
      layout.setCell(
        'rate',
        const FieldCell(
          nested: [(key: 'uom', style: NestedStyle.bold, label: false)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('UOM'), findsNothing);
      final unit = nestedText('rate', 'uom');
      expect(find.descendant(of: unit, matching: find.text('Doz')), findsOne);
      expect(
        tester.getTopLeft(unit).dy,
        greaterThan(tester.getTopLeft(find.text('100.00')).dy),
      );

      // Reset to defaults returns to the layout the card starts with.
      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      expect(layout.layout.value, posUploadItemLayout);
      Navigator.of(tester.element(find.text('POS Upload Item'))).pop();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: nested, matching: find.text('RC-77')),
        findsOne,
      );
      expect(unit, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a cell takes its width and shows on its condition', (
      tester,
    ) async {
      _served = {..._row}..remove('ref_code');
      await pumpItems(tester);
      final layout = Get.find<PosUploadFormController>().itemLayout;

      // Half the line each: two to a line without a column count.
      for (final key in ['qty', 'stock_qty', 'rate', 'amount']) {
        layout.setCell(key, const FieldCell(width: 50));
      }
      await tester.pumpAndSettle();
      expect(top(tester, 'Quantity'), top(tester, 'Qty in Stock UOM'));
      expect(top(tester, 'Rate'), greaterThan(top(tester, 'Quantity')));
      expect(left(tester, 'Rate'), left(tester, 'Quantity'));
      expect(left(tester, 'Amount'), left(tester, 'Qty in Stock UOM'));

      // The full line: the next cell starts a new one.
      layout.setCell('qty', const FieldCell(width: 100));
      await tester.pumpAndSettle();
      expect(
        top(tester, 'Qty in Stock UOM'),
        greaterThan(top(tester, 'Quantity')),
      );
      expect(left(tester, 'Qty in Stock UOM'), left(tester, 'Quantity'));

      // This row has no Ref Code: a cell that waits for one is left out, and
      // a nested Ref Code without its label is too.
      layout.setCell('amount', const FieldCell(showWhen: 'ref_code'));
      layout.setCell(
        'rate',
        const FieldCell(
          nested: [(key: 'ref_code', style: NestedStyle.normal, label: false)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Amount'), findsNothing);
      expect(find.text('Rate'), findsOneWidget);
      expect(find.text('—'), findsNothing);
      layout.setCell('amount', const FieldCell(showWhen: 'rate'));
      await tester.pumpAndSettle();
      expect(find.text('Amount'), findsOneWidget);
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
