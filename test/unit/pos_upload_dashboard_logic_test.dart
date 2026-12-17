import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_logic.dart';

SalesNode _manager(String label, double amount, {bool unassigned = false}) =>
    SalesNode(
      id: label,
      label: label,
      totalAmount: amount,
      isUnassigned: unassigned,
    );

void main() {
  test('rows become managers with their customers, in server order', () {
    final nodes = parseSalesNodes([
      {
        'node_id': 'manager:b@x.com',
        'parent_id': null,
        'row_type': 'manager',
        'rank': 1,
        'label': 'Bea',
        'currency': 'AED',
        'total_amount': 90.5,
        'share': 75,
        'upload_count': 3,
        'customer_count': 1,
        'top_item': 'BELT',
        'top_item_amount': 60,
        'top_item_by_qty': 'WALLET',
        'top_item_stock_qty': 144,
      },
      {
        'node_id': 'manager:b@x.com|customer:C1',
        'parent_id': 'manager:b@x.com',
        'row_type': 'customer',
        'label': 'Shop One',
        'total_amount': 90.5,
      },
      {
        'node_id': 'manager:',
        'parent_id': null,
        'row_type': 'unassigned',
        'rank': null,
        'label': 'Not assigned',
        'total_amount': 30,
      },
      ['Total', 120.5],
    ]);

    expect(nodes.map((n) => n.label), ['Bea', 'Not assigned']);
    expect(nodes.first.rank, 1);
    expect(nodes.first.topItem, 'BELT');
    expect(nodes.first.topItemByQty, 'WALLET');
    expect(nodes.first.topItemQty, 144);
    expect(nodes.first.customers.single.label, 'Shop One');
    expect(nodes.last.isUnassigned, isTrue);
    expect(nodes.last.rank, isNull);
    expect(nodes.last.customers, isEmpty);
  });

  test('search keeps a matching manager whole, else only the customers', () {
    final managers = [
      _manager('Bea', 2).withCustomers([
        const SalesNode(id: '1', label: 'Shop One', topItem: 'BELT'),
        const SalesNode(id: '2', label: 'Shop Two'),
      ]),
      _manager('Carl', 1),
    ];
    expect(searchSalesNodes(managers, ' '), managers);
    expect(searchSalesNodes(managers, 'bea').single.customers, hasLength(2));
    expect(
      searchSalesNodes(managers, 'belt').single.customers.single.label,
      'Shop One',
    );
    expect(searchSalesNodes(managers, 'nobody'), isEmpty);
  });

  test('unassigned sales matter once they reach the lead of first place', () {
    final ranked = [_manager('Bea', 100), _manager('Carl', 70)];
    expect(unassignedCouldChangeFirst(ranked), isFalse);
    expect(
      unassignedCouldChangeFirst([
        ...ranked,
        _manager('None', 29, unassigned: true),
      ]),
      isFalse,
    );
    expect(
      unassignedCouldChangeFirst([
        ...ranked,
        _manager('None', 30, unassigned: true),
      ]),
      isTrue,
    );
    expect(
      unassignedCouldChangeFirst([_manager('None', 30, unassigned: true)]),
      isFalse,
    );
  });

  test('periods', () {
    final now = DateTime(2027, 1, 15, 18, 30);
    final today = DateTime(2027, 1, 15);
    expect(SalesPeriod.thisMonth.range(now), (
      from: DateTime(2027, 1, 1),
      to: today,
    ));
    expect(SalesPeriod.lastMonth.range(now), (
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    ));
    expect(SalesPeriod.thisYear.range(now), (
      from: DateTime(2027, 1, 1),
      to: today,
    ));
    expect(SalesPeriod.thisQuarter.range(DateTime(2026, 12, 17)), (
      from: DateTime(2026, 10, 1),
      to: DateTime(2026, 12, 17),
    ));
    expect(SalesPeriod.allTime.range(now), (from: null, to: null));
  });
}
