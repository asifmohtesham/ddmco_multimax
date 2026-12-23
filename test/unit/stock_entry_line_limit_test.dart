// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/stock_entry_model.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/data/providers/stock_entry_provider.dart';
import 'package:multimax/app/data/services/data_wedge_service.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/data/models/mr_item_row.dart';
import 'package:multimax/app/modules/stock_entry/form/stock_entry_form_controller.dart';
import 'package:multimax/app/modules/stock_entry/form/stock_entry_item_form_controller.dart';

// The limit of a POS Upload line on a Stock Entry: goods, buckles, loops and
// tags each have the line's quantity to themselves.

class _Storage extends Fake implements StorageService {
  @override
  String getCompany() => 'Test Company';

  @override
  int getAutoSaveDelay() => 1;
}

class _DataWedge extends GetxService implements DataWedgeService {
  @override
  final scannedCode = ''.obs;

  @override
  Future<String?> getVersion() async => null;

  @override
  void injectScan(String code) => scannedCode.value = code;
}

class _Api extends Fake implements ApiProvider {}

Map<String, dynamic> _row(
  String name,
  String group,
  num qty, {
  String serial = '1',
}) => {
  'name': name,
  'item_code': name,
  'item_name': name,
  'item_group': group,
  'qty': qty,
  'custom_invoice_serial_number': serial,
};

void main() {
  late StockEntryFormController entry;

  setUp(() {
    Get.testMode = true;
    Get.put<ApiProvider>(_Api());
    Get.put<StorageService>(_Storage());
    Get.put<DataWedgeService>(_DataWedge());
    Get.put(ScanService());
    Get.put(StockEntryProvider());
    Get.put(PosUploadProvider());
    entry = StockEntryFormController();
  });
  tearDown(Get.reset);

  void open(List<Map<String, dynamic>> rows) {
    entry
      ..entrySource = StockEntrySource.posUpload
      ..posUploadSerialOptions.value = ['1', '2']
      ..stockEntry.value = StockEntry.fromJson({
        'name': 'SE-1',
        'docstatus': 0,
        'purpose': 'Material Issue',
        'stock_entry_type': 'Material Issue',
        'items': rows,
      })
      ..posUpload.value = PosUpload.fromJson({
        'name': 'MX-1',
        'items': [
          for (final (idx, qty) in [(1, 6), (2, 100)])
            {
              'idx': idx,
              'item_name': 'Line $idx',
              'uom': 'Nos',
              'conversion_factor': 1,
              'stock_uom': 'Nos',
              'stock_qty': qty,
            },
        ],
      });
  }

  /// Adds a scanned item; true when it was accepted.
  bool add(WidgetTester tester, String group, double qty, {String line = '1'}) {
    final before = entry.stockEntry.value!.items.length;
    entry
      ..currentItemCode = 'NEW-$group'
      ..addItem(qty, null, null, null, null, null, line, itemGroup: group);
    return entry.stockEntry.value!.items.length > before;
  }

  testWidgets('belts leave room for their buckles, loops and tags', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    open([_row('BELT', 'Belts', 6)]);
    for (final group in ['Buckles', 'Loops', 'Tags']) {
      expect(entry.remainingQtyForSerial('1', itemGroup: group), 6);
      expect(add(tester, group, 7), isFalse, reason: '7 $group');
      expect(add(tester, group, 6), isTrue, reason: '6 $group');
      expect(add(tester, group, 1), isFalse, reason: 'one more of $group');
    }
    expect(entry.stockEntry.value!.items.last.itemGroup, 'Tags');
    expect(entry.scannedQtyOfLine('1'), 6);
    await tester.pumpAndSettle();
  });

  testWidgets('buckles leave room for their belts, and no more', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    open([_row('BUCKLE', 'Buckles', 6)]);
    expect(add(tester, 'Belts', 7), isFalse);
    expect(add(tester, 'Belts', 6), isTrue);
    expect(add(tester, 'Straps', 1), isFalse, reason: 'goods share one limit');
    await tester.pumpAndSettle();
  });

  testWidgets('an edit is limited by the rows of the same kind', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    open([
      _row('BELT', 'Belts', 6),
      _row('BUCKLE-A', 'Buckles', 2),
      _row('BUCKLE-B', 'Buckles', 1),
    ]);
    double edit(double qty, {String? group}) {
      entry.updateItem(
        'BUCKLE-A', qty, null, null, null, null, null, '1',
        itemGroup: group,
      );
      return entry.stockEntry.value!.items[1].qty;
    }

    expect(edit(6), 2, reason: 'refused');
    expect(edit(5), 5);
    // An Item regrouped since the row was saved counts as what it is now.
    expect(edit(6, group: 'Tags'), 6);
    expect(entry.stockEntry.value!.items[1].itemGroup, 'Tags');
    await tester.pumpAndSettle();
  });

  testWidgets('Allow Full goes past the limit', (tester) async {
    open([_row('BUCKLE', 'Buckles', 6)]);
    entry
      ..currentItemCode = 'NEW'
      ..addItem(
        4, null, null, null, null, null, '1',
        itemGroup: 'Buckles',
        bypassPosCap: true,
      );
    expect(entry.stockEntry.value!.items, hasLength(2));
  });

  test('the line card counts the goods, unless there are only parts', () {
    open([
      _row('BUCKLE', 'Buckles', 6),
      _row('BELT', 'Belts', 4, serial: '2'),
    ]);
    expect(entry.scannedQtyOfLine('1'), 0);
    expect(entry.scannedQtyOfLine('2'), 4);
    open([_row('BUCKLE', 'Buckles', 6)]);
    expect(entry.scannedQtyOfLine('1'), 6);
  });

  testWidgets('the item sheet uses the scanned group', (tester) async {
    open([_row('BELT', 'Belts', 6), _row('BUCKLE', 'Buckles', 2)]);
    final sheet = Get.put(StockEntryItemFormController());
    await tester.runAsync(
      () => sheet.initialise(
        parent: entry,
        code: 'NEW',
        name: 'NEW',
        itemGroup: 'Buckles',
      ),
    );
    sheet.selectedSerial.value = '1';
    expect(sheet.itemGroup.value, 'Buckles');
    expect(sheet.effectiveMaxQty, 4);
    expect(sheet.serialDropdownItems.first.isFull, isFalse);
    expect(sheet.sumQtyUsedForSerial('1'), 2);
    sheet
      ..itemGroup.value = 'Belts'
      ..editingItemName.value = 'BELT';
    expect(sheet.effectiveMaxQty, 6);
    expect(
      sheet.serialDropdownItems.first.isFull,
      isFalse,
      reason: 'the edited row does not fill its own line',
    );
    sheet.editingItemName.value = null;
    expect(sheet.effectiveMaxQty, 0);
    expect(sheet.serialDropdownItems.first.isFull, isTrue);
  });

  testWidgets('switching Allow Full rechecks the typed quantity', (
    tester,
  ) async {
    open([_row('BELT', 'Belts', 6), _row('BUCKLE', 'Buckles', 6)]);
    entry.stockEntryType.value = 'Material Issue';
    final sheet = Get.put(StockEntryItemFormController());
    await tester.runAsync(
      () => sheet.initialise(
        parent: entry,
        code: 'BELT',
        name: 'BELT',
        itemGroup: 'Belts',
      ),
    );
    // Everything but the quantity is in order; the rack holds 10.
    sheet
      ..editingItemName.value = 'BELT'
      ..selectedSerial.value = '1'
      ..isBatchValid.value = true
      ..batchBalance.value = 50
      ..sourceRackController.text = 'RACK'
      ..isSourceRackValid.value = true
      ..rackBalance.value = 10
      ..qtyController.text = '8'
      ..validateSheet();
    expect(sheet.qtyError.value, 'Qty cannot exceed 6');
    expect(sheet.isSheetValid.value, isFalse);

    sheet.allowFullSerials.value = true;
    expect(sheet.qtyError.value, '');
    expect(sheet.isQtyValid.value, isTrue);
    expect(sheet.isSheetValid.value, isTrue);

    sheet.allowFullSerials.value = false;
    expect(sheet.qtyError.value, 'Qty cannot exceed 6');
    expect(sheet.isSheetValid.value, isFalse);

    // The stock still limits the row.
    sheet
      ..qtyController.text = '12'
      ..allowFullSerials.value = true;
    expect(sheet.qtyError.value, 'Qty cannot exceed 10');
    expect(sheet.isSheetValid.value, isFalse);
  });
}
