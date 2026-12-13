import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/shared/item_sheet/rack_picker_controller.dart';

class _EmptySettings {
  T? read<T>(String key) => null;
}

/// Stock Ledger columns as erp-testing (v16.60) returns them with a batch
/// filter; `batch_no` stays empty because v16 keeps the batch in the bundle.
const _columns = [
  {'fieldname': 'date'},
  {'fieldname': 'rack'},
  {'fieldname': 'in_qty'},
  {'fieldname': 'out_qty'},
  {'fieldname': 'qty_after_transaction'},
  {'fieldname': 'warehouse'},
  {'fieldname': 'voucher_no'},
  {'fieldname': 'batch_no'},
];

List<Object?> _row(String? rack, num inQty, num outQty, String? warehouse,
        String? voucher, {String? batch}) =>
    ['2025-08-01', rack, inQty, outQty, 0, warehouse, voucher, batch];

class _PickerApi extends ApiProvider {
  _PickerApi(this.rows);
  final List<Map<String, dynamic>> rows;
  String? lastBatch;

  @override
  Future<List<String>> getRacksByWarehouse(String warehouse) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getStockBalanceWithDimension({
    required String itemCode,
    String? warehouse,
    List<String> warehouses = const [],
    String? batchNo,
  }) async {
    lastBatch = batchNo;
    return rows;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ApiProvider.parseRackBatchLedger', () {
    test('sums the batch movements per warehouse and rack', () {
      final rows = ApiProvider.parseRackBatchLedger({
        'columns': _columns,
        'result': [
          [null, null, null, null, 0.0, null, null, null], // opening
          _row('KA-WH-DXB1-BLOCK 1', 1338, 0, 'WH-DXB1 - KA', 'PR-1'),
          _row('KA-WH-DXB1-BLOCK 1', 0, -240, 'WH-DXB1 - KA', 'STE-1'),
          _row('KA-WH-DXB1-114B', 240, 0, 'WH-DXB1 - KA', 'STE-1'),
          _row('KA-WH-DXB1-114B', 0, -24, 'WH-DXB1 - KA', 'DN-1'),
          _row('KA-POS-DXB2-100A', 84, 0, 'POS-DXB2 - KA', 'STE-2'),
        ],
      }, batchNo: '20014360-T3N');

      expect(rows, [
        {'rack': 'KA-WH-DXB1-BLOCK 1', 'qty': 1098.0, 'warehouse': 'WH-DXB1 - KA'},
        {'rack': 'KA-WH-DXB1-114B', 'qty': 216.0, 'warehouse': 'WH-DXB1 - KA'},
        {'rack': 'KA-POS-DXB2-100A', 'qty': 84.0, 'warehouse': 'POS-DXB2 - KA'},
      ]);
    });

    test('drops racks that net to zero or less and rows without a rack', () {
      final rows = ApiProvider.parseRackBatchLedger({
        'columns': _columns,
        'result': [
          _row('A-1', 60, 0, 'WH', 'V1'),
          _row('A-1', 0, -60, 'WH', 'V2'),
          _row('A-2', 0, -12, 'WH', 'V3'),
          _row(null, 0, -186, 'WH', 'V4'),
          _row('', 50, 0, 'WH', 'V5'),
          _row('A-3', 5, 0, 'WH', 'V6'),
        ],
      }, batchNo: 'B');
      expect(rows.map((r) => r['rack']), ['A-3']);
    });

    test('ignores rows of another batch when the ledger splits a bundle', () {
      final rows = ApiProvider.parseRackBatchLedger({
        'columns': _columns,
        'result': [
          _row('A-1', 10, 0, 'WH', 'V1', batch: 'B'),
          _row('A-1', 99, 0, 'WH', 'V1', batch: 'OTHER'),
          _row('A-2', 7, 0, 'WH', 'V2', batch: 'OTHER'),
        ],
      }, batchNo: 'B');
      expect(rows, [
        {'rack': 'A-1', 'qty': 10.0, 'warehouse': 'WH'},
      ]);
    });

    test('keeps only the chosen warehouses when several are selected', () {
      final rows = ApiProvider.parseRackBatchLedger({
        'columns': _columns,
        'result': [
          _row('A-1', 10, 0, 'WH-A', 'V1'),
          _row('B-1', 20, 0, 'WH-B', 'V2'),
          _row('C-1', 30, 0, 'WH-C', 'V3'),
        ],
      }, batchNo: 'B', warehouses: {'WH-A', 'WH-B'});
      expect(rows.map((r) => r['rack']), ['B-1', 'A-1']);
    });

    test('reads map rows, actual_qty and skips total rows', () {
      final rows = ApiProvider.parseRackBatchLedger({
        'columns': [
          {'fieldname': 'rack'},
          {'fieldname': 'actual_qty'},
          {'fieldname': 'warehouse'},
          {'fieldname': 'voucher_no'},
        ],
        'result': [
          {'rack': 'A-1', 'actual_qty': '12', 'warehouse': 'WH', 'voucher_no': 'V1'},
          {'rack': 'A-1', 'actual_qty': -2, 'warehouse': 'WH', 'voucher_no': 'V2'},
          {'rack': 'A-1', 'actual_qty': 500, 'warehouse': 'WH', 'voucher_no': 'Total',
            'is_total_row': 1},
        ],
      }, batchNo: 'B');
      expect(rows, [
        {'rack': 'A-1', 'qty': 10.0, 'warehouse': 'WH'},
      ]);
    });

    test('returns nothing for a reply without a result list', () {
      expect(ApiProvider.parseRackBatchLedger({}, batchNo: 'B'), isEmpty);
    });
  });

  group('getStockBalanceWithDimension with a batch', () {
    late List<(String, Map<String, dynamic>)> requests;
    late ApiProvider api;

    setUp(() async {
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => 'build');
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Get.put(StorageService.withStorage(_EmptySettings()));
      addTearDown(Get.reset);
      api = ApiProvider();
      await api.initDio();
      requests = [];
      api.dio.interceptors
        ..clear()
        ..add(InterceptorsWrapper(onRequest: (request, handler) {
          final query = request.queryParameters;
          final report = query['report_name'] as String?;
          if (report != null) {
            requests.add((
              report,
              jsonDecode(query['filters'] as String) as Map<String, dynamic>,
            ));
          }
          handler.resolve(Response(
            requestOptions: request,
            statusCode: 200,
            data: {
              'message': report == 'Stock Ledger'
                  ? {
                      'columns': _columns,
                      'result': [
                        _row('A-1', 120, 0, 'WH-A', 'V1'),
                        _row('B-1', 30, 0, 'WH-B', 'V2'),
                        _row('C-1', 40, 0, 'WH-C', 'V3'),
                      ],
                    }
                  : report == null
                      ? {'erpnext': {'version': '16.60.0'}}
                      : {'result': <dynamic>[]},
            },
          ));
        }));
    });

    test('reads the Stock Ledger, not Stock Balance', () async {
      final rows = await api.getStockBalanceWithDimension(
        itemCode: '2001436',
        warehouse: 'WH-A',
        batchNo: ' 20014360-T3N ',
      );
      final (report, filters) = requests.single;
      expect(report, 'Stock Ledger');
      expect(filters['batch_no'], '20014360-T3N');
      expect(filters['warehouse'], 'WH-A');
      expect(filters['item_code'], ['2001436']);
      expect(filters['from_date'], '2000-01-01');
      expect(rows.first, {'rack': 'A-1', 'qty': 120.0, 'warehouse': 'WH-A'});
    });

    test('filters a warehouse selection locally', () async {
      final rows = await api.getStockBalanceWithDimension(
        itemCode: '2001436',
        warehouses: ['WH-B', 'WH-C'],
        batchNo: 'B',
      );
      expect(requests.single.$2.containsKey('warehouse'), isFalse);
      expect(rows.map((r) => r['rack']), ['C-1', 'B-1']);
    });

    test('without a batch it still asks Stock Balance', () async {
      await api.getStockBalanceWithDimension(itemCode: '2001436', batchNo: ' ');
      expect(requests.single.$1, 'Stock Balance');
      expect(requests.single.$2.containsKey('batch_no'), isFalse);
    });
  });

  group('RackPickerController.load', () {
    setUpAll(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => '/tmp/test_cookies',
      );
    });
    tearDown(() => Get.deleteAll(force: true));

    test('with a batch it lists only the batch racks, sufficient first', () async {
      final api = _PickerApi([
        {'rack': 'KA-WH-DXB1-114A', 'qty': 24.0, 'warehouse': 'WH-DXB1 - KA'},
        {'rack': 'KA-WH-DXB1-151A', 'qty': 240.0, 'warehouse': 'WH-DXB1 - KA'},
        {'rack': 'KA-WH-DXB1-BLOCK 1', 'qty': 90.0, 'warehouse': 'WH-DXB1 - KA'},
      ]);
      Get.put<ApiProvider>(api);
      final ctrl = Get.put(RackPickerController());
      await ctrl.load(
        itemCode: '2001436',
        batchNo: '20014360-T3N',
        warehouse: '',
        requestedQty: 60,
        currentRack: '',
        // Item-wide balances: 148B holds other batches only.
        fallbackMap: const {'KA-WH-DXB1-148B': 480.0},
      );
      expect(api.lastBatch, '20014360-T3N');
      expect(ctrl.usedFallback.value, isFalse);
      expect(ctrl.entries.map((e) => (e.rackName, e.availableQty)), [
        ('KA-WH-DXB1-151A', 240.0),
        ('KA-WH-DXB1-BLOCK 1', 90.0),
        ('KA-WH-DXB1-114A', 24.0),
      ]);
      expect(ctrl.entries.last.isSufficient, isFalse);
    });

    test('with a batch and no batch stock it shows nothing, not item stock',
        () async {
      Get.put<ApiProvider>(_PickerApi(const []));
      final ctrl = Get.put(RackPickerController());
      await ctrl.load(
        itemCode: '2001436',
        batchNo: '20014360-T3N',
        warehouse: '',
        requestedQty: 1,
        currentRack: '',
        fallbackMap: const {'KA-WH-DXB1-148B': 480.0},
      );
      expect(ctrl.entries, isEmpty);
      expect(ctrl.usedFallback.value, isFalse);
    });

    test('without a batch it still falls back to the item map', () async {
      Get.put<ApiProvider>(_PickerApi(const []));
      final ctrl = Get.put(RackPickerController());
      await ctrl.load(
        itemCode: '2001436',
        batchNo: '',
        warehouse: '',
        requestedQty: 1,
        currentRack: '',
        fallbackMap: const {'KA-WH-DXB1-148B': 480.0},
      );
      expect(ctrl.entries.single.rackName, 'KA-WH-DXB1-148B');
      expect(ctrl.usedFallback.value, isTrue);
    });
  });
}
