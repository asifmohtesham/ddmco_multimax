import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_outline_sheet.dart';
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

    PosUploadFormController form() => Get.find<PosUploadFormController>();
    FieldsOutline outline() => FieldsOutline.of(
      form().itemFields.state.value,
      form().itemLayout.layout.value,
    );
    Finder show(String key) => find.byKey(ValueKey(('show', key)));
    Finder settings(String key) => find.byKey(ValueKey(('settings', key)));
    Finder handle(String key) => find.byKey(ValueKey(('handle', key)));

    Future<void> openFields(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      expect(find.byType(FieldsOutlineSheet), findsOneWidget);
    }

    Future<void> closeFields(WidgetTester tester) async {
      Navigator.of(tester.element(find.byType(FieldsOutlineSheet))).pop();
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    /// Stepwise, as a finger moves.
    Future<void> drag(WidgetTester tester, Finder finder, Offset by) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(finder));
      for (var step = 0; step < 10; step++) {
        await gesture.moveBy(by / 10);
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('a tick shows or hides a field, wherever it is', (
      tester,
    ) async {
      await pumpItems(tester);
      await openFields(tester);
      // The name is the card's title: it has no tick to take away.
      expect(show('item_name'), findsNothing);
      expect(handle('item_name'), findsNothing);
      expect(find.text('Always shown'), findsOneWidget);

      await tap(tester, show('ref_code'));
      await tap(tester, show('uom'));
      await tap(tester, show('rate'));
      await tap(tester, show('conversion_factor'));
      await closeFields(tester);

      expect(find.text('RC-77'), findsNothing);
      expect(
        find.byKey(const ValueKey(('nested', 'qty', 'uom'))),
        findsNothing,
      );
      expect(find.text('Quantity'), findsOneWidget);
      expect(find.text('Rate'), findsNothing);
      expect(find.text('UOM Conversion Factor'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('labels go off and on together', (tester) async {
      await pumpItems(tester);
      await openFields(tester);
      await tap(tester, find.byKey(const ValueKey('field-labels')));
      await closeFields(tester);
      for (final label in ['Quantity', 'Qty in Stock UOM', 'Rate', 'Amount']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      expect(find.text('400.00'), findsWidgets);

      await openFields(tester);
      await tap(tester, find.byKey(const ValueKey('field-labels')));
      await closeFields(tester);
      expect(find.text('Quantity'), findsOneWidget);
      // The name and the units never had one.
      expect(find.text('Item Name'), findsNothing);
      expect(find.text('UOM'), findsNothing);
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
      await closeFields(tester);

      // Two to a line, the second line under the first.
      expect(top(tester, 'Quantity'), top(tester, 'Qty in Stock UOM'));
      expect(top(tester, 'Rate'), top(tester, 'Amount'));
      expect(top(tester, 'Rate'), greaterThan(top(tester, 'Quantity')));
      expect(left(tester, 'Rate'), left(tester, 'Quantity'));
      expect(left(tester, 'Amount'), left(tester, 'Qty in Stock UOM'));

      // Reset to defaults returns to as many as fit.
      await tester.tap(find.byTooltip('Fields'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await closeFields(tester);
      expect(top(tester, 'Quantity'), top(tester, 'Amount'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a drag moves a field and what is in it', (tester) async {
      await pumpItems(tester);
      await openFields(tester);
      final rows =
          tester.getCenter(handle('rate')).dy -
          tester.getCenter(handle('qty')).dy;
      await drag(tester, handle('rate'), Offset(0, -rows - 10));
      expect(outline().fields.map((it) => it.key).take(3), [
        'item_name',
        'rate',
        'qty',
      ]);
      expect(outline().parentOf('rate_uom')!.key, 'rate');
      await closeFields(tester);
      expect(left(tester, 'Rate'), lessThan(left(tester, 'Quantity')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a drag sideways nests a field and takes it out', (
      tester,
    ) async {
      await pumpItems(tester);
      await openFields(tester);
      await drag(tester, handle('amount'), const Offset(40, 0));
      expect(outline().parentOf('amount')!.key, 'stock_uom_rate');
      await drag(tester, handle('amount'), const Offset(-40, 0));
      expect(outline().parentOf('amount'), isNull);
      expect(outline().shows('amount'), isTrue);

      // A nested field that shows still does on its own, and the reverse.
      await drag(tester, handle('ref_code'), const Offset(-40, 0));
      expect(outline().parentOf('ref_code'), isNull);
      expect(outline().shows('ref_code'), isTrue);
      expect(form().itemFields.shows('ref_code'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('handles are clear of the back gesture at the edge', (
      tester,
    ) async {
      tester.view.systemGestureInsets = const FakeViewPadding(
        left: 30,
        right: 30,
      );
      await pumpItems(tester);
      await openFields(tester);
      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      final edge = 30 / tester.view.devicePixelRatio;
      expect(
        tester.getTopRight(handle('qty')).dx,
        lessThanOrEqualTo(width - edge),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('an interrupted drag changes nothing', (tester) async {
      await pumpItems(tester);
      await openFields(tester);
      final before = form().itemLayout.layout.value;
      final gesture = await tester.startGesture(
        tester.getCenter(handle('amount')),
      );
      await gesture.moveBy(const Offset(40, -60));
      await tester.pump();
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(form().itemLayout.layout.value, same(before));
    });

    for (final bar in [0.0, 32.0]) {
      testWidgets('a held field at the edge scrolls the list, bar $bar', (
        tester,
      ) async {
        await pumpItems(tester);
        tester.view.viewPadding = FakeViewPadding(
          bottom: bar * tester.view.devicePixelRatio,
        );
        tester.view.physicalSize = const Size(400, 640);
        await tester.pumpAndSettle();
        await openFields(tester);
        final position = tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(FieldsOutlineSheet),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        // Low in the sheet, with more of the list below it.
        Scrollable.ensureVisible(tester.element(handle('qty')), alignment: .8);
        await tester.pumpAndSettle();
        final from = position.pixels;
        expect(from, lessThan(position.maxScrollExtent));
        final gesture = await tester.startGesture(
          tester.getCenter(handle('qty')),
        );
        await gesture.moveTo(Offset(370, 636 - bar));
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(position.pixels, greaterThan(from));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(outline().fields.last.key, 'qty');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a name opens the settings of its field', (tester) async {
      await pumpItems(tester);
      await openFields(tester);
      Finder set(String what, String key) =>
          find.byKey(ValueKey(('set-$what', key)));

      // The title always shows, stays where it is and has the full line.
      await tap(tester, settings('item_name'));
      expect(find.text('Always shown'), findsOneWidget);
      for (final what in ['show', 'place', 'width']) {
        expect(set(what, 'item_name'), findsNothing, reason: what);
      }
      await tap(
        tester,
        find.descendant(
          of: set('beside', 'item_name'),
          matching: find.text('Beside'),
        ),
      );
      // Back goes to the list, not out of the sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(settings('item_name'), findsOneWidget);

      await tap(tester, settings('ref_code'));
      await tap(tester, set('label', 'ref_code'));
      await tap(
        tester,
        find.descendant(
          of: set('style', 'ref_code'),
          matching: find.text('Bold'),
        ),
      );
      expect(outline().find('ref_code')!.style, NestedStyle.bold);
      // One inside another has no width of its own.
      expect(set('width', 'ref_code'), findsNothing);
      await closeFields(tester);
      final title = find.text('BELTS CASUAL PSTG');
      final nested = find.byKey(
        const ValueKey(('nested', 'item_name', 'ref_code')),
      );
      expect(
        find.descendant(
          of: nested,
          matching: find.text('Ref Code: RC-77', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(nested).dx,
        greaterThan(tester.getTopRight(title).dx),
      );

      // Another place, from the list of places.
      await openFields(tester);
      await tap(tester, settings('ref_code'));
      await tap(tester, set('place', 'ref_code'));
      await tester.tap(find.text('Inside Amount').last);
      await tester.pumpAndSettle();
      expect(outline().parentOf('ref_code')!.key, 'amount');
      await tap(tester, find.byTooltip('Back to Fields'));

      await tap(tester, settings('rate'));
      expect(set('width', 'rate'), findsOneWidget);
      await tap(tester, find.byTooltip('Move Rate up'));
      expect(outline().siblingsOf('rate').indexOf('rate'), 1);
      await tap(tester, find.byTooltip('Back to Fields'));

      await tap(tester, find.text('Reset'));
      expect(form().itemLayout.layout.value, posUploadItemLayout);
      await closeFields(tester);
      expect(find.text('RC-77'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a condition from an earlier version can be taken away', (
      tester,
    ) async {
      await pumpItems(tester);
      form().itemLayout.setCell('amount', const FieldCell(showWhen: 'rate'));
      await tester.pumpAndSettle();
      await openFields(tester);
      await tap(tester, settings('amount'));
      expect(find.text('Only when Rate has a value'), findsOneWidget);
      await tap(tester, find.text('Show always'));
      expect(outline().find('amount')!.showWhen, isNull);
      expect(find.text('Only when Rate has a value'), findsNothing);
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
          nested: [
            NestedField(
              key: 'ref_code',
              style: NestedStyle.normal,
              label: false,
            ),
          ],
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
      // Each on its own, with its label.
      controller.itemLayout.setLayout(defaultFieldsLayout);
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
      form().itemLayout.setLayout(defaultFieldsLayout);
      final fields = form().itemFields;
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
