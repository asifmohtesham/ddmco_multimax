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

  test('periods say what they compare with', () {
    expect(SalesPeriod.thisMonth.compareBy, 'Month');
    expect(SalesPeriod.lastMonth.compareBy, 'Month');
    expect(SalesPeriod.thisQuarter.compareBy, 'Quarter');
    expect(SalesPeriod.thisYear.compareBy, 'Year');
    expect(SalesPeriod.allTime.compareBy, isNull);
  });

  test('rows carry the comparison and the top 10 share', () {
    final node = parseSalesNodes([
      {
        'node_id': 'manager:b@x.com',
        'parent_id': null,
        'label': 'Bea',
        'total_amount': 120,
        'previous_amount': 100,
        'change_amount': 20,
        'change_percent': 20,
        'is_new': 0,
        'top10_share': 76.37,
      },
      {
        'node_id': 'manager:b@x.com|customer:C1',
        'parent_id': 'manager:b@x.com',
        'label': 'Shop One',
        'total_amount': 120,
        'previous_amount': 0,
        'change_amount': 120,
        'change_percent': null,
        'is_new': 1,
      },
    ]).single;
    expect(node.previousAmount, 100);
    expect(node.top10Share, 76.37);
    expect(changeLabel(node), '+20.0%');
    final customer = node.customers.single;
    expect(customer.isNew, isTrue);
    expect(changeLabel(customer), 'New');

    // A first-version report: nothing to compare.
    final old = parseSalesNodes([
      {'node_id': 'manager:', 'parent_id': null, 'label': 'Not assigned'},
    ]).single;
    expect(old.previousAmount, isNull);
    expect(old.isNew, isFalse);
    expect(changeLabel(old), isNull);
  });

  test('percent changes', () {
    expect(percentChange(8.24), '+8.2%');
    expect(percentChange(-3), '−3.0%');
    expect(percentChange(0.01), '0.0%');
    expect(percentChange(-0.04), '0.0%');
  });

  test('the summary gives the period before or why there is none', () {
    final summary = summaryByKey([
      {'label': 'Total Amount', 'value': 5},
      {
        'key': 'previous_period',
        'value': 900,
        'from_date': '2025-12-01',
        'to_date': '2025-12-17',
        'change_amount': -90,
        'change_percent': -10,
      },
      {'key': 'top10_share', 'value': 45.24, 'customer_count': 343},
      'not a map',
    ]);
    expect(summary.keys, ['previous_period', 'top10_share']);
    final comparison = SalesComparison.fromSummary(summary['previous_period'])!;
    expect(comparison.available, isTrue);
    expect(comparison.from, DateTime(2025, 12));
    expect(comparison.previousTotal, 900);
    expect(comparison.changePercent, -10);
    expect(topCustomersFromSummary(summary['top10_share']), (
      share: 45.24,
      customerCount: 343,
    ));

    final none = SalesComparison.fromSummary({
      'key': 'previous_period',
      'value': 'No comparison: POS Upload data starts on 19 Jun 2025.',
      'from_date': null,
      'to_date': null,
    })!;
    expect(none.available, isFalse);
    expect(none.note, startsWith('No comparison'));
    expect(SalesComparison.fromSummary(null), isNull);
    expect(topCustomersFromSummary(null), isNull);
    expect(summaryByKey(null), isEmpty);
  });

  test('stopped customers: only their rows, searchable by manager', () {
    final customers = parseStoppedCustomers([
      {
        'node_id': 'stopped:customer:C1',
        'row_type': 'stopped',
        'label': 'Old Shop',
        'customer': 'C1',
        'account_manager': 'b@x.com',
        'account_manager_name': 'Bea',
        'last_upload_date': '2026-08-31',
        'days_since': 108,
        'total_amount': 900,
        'upload_count': 2,
        'currency': 'AED',
      },
      {
        'node_id': 'stopped:text:gone',
        'row_type': 'stopped',
        'label': 'Gone Store',
        'account_manager_name': null,
        'note': 'Linked Customer is not set',
      },
      {'node_id': 'manager:', 'row_type': 'unassigned', 'label': 'x'},
    ]);
    expect(customers.map((c) => c.label), ['Old Shop', 'Gone Store']);
    expect(customers.first.lastUpload, DateTime(2026, 8, 31));
    expect(customers.first.daysSince, 108);
    expect(customers.last.accountManagerName, 'Not assigned');
    expect(searchStoppedCustomers(customers, 'bea').single.label, 'Old Shop');
    expect(searchStoppedCustomers(customers, 'B@X').single.label, 'Old Shop');
    expect(
      searchStoppedCustomers(customers, 'gone').single.label,
      'Gone Store',
    );
    expect(searchStoppedCustomers(customers, ''), customers);
    expect(
      stoppedSinceFromSummary({'cutoff_date': '2026-09-17', 'months': 3}),
      (cutoff: DateTime(2026, 9, 17), months: 3),
    );
  });

  test('targets come from the rows and the summary', () {
    final node = parseSalesNodes([
      {
        'node_id': 'manager:b@x.com',
        'parent_id': null,
        'label': 'Bea',
        'target_amount': 1000,
        'target_achieved': 71,
      },
      {'node_id': 'manager:c@x.com', 'parent_id': null, 'label': 'Carl'},
    ]);
    expect(node.first.targetAmount, 1000);
    expect(node.first.targetAchieved, 71);
    expect(node.last.targetAmount, isNull);
    expect(
      targetFromSummary({
        'key': 'target',
        'value': 1500,
        'achieved_amount': 900,
        'achieved_percent': 60,
        'manager_count': 2,
      }),
      (
        target: 1500.0,
        achievedAmount: 900.0,
        achievedPercent: 60.0,
        managerCount: 2,
      ),
    );
    expect(targetFromSummary(null), isNull);
  });
}
