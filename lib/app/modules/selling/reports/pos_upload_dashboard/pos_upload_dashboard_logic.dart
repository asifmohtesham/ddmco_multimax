/// One row of the "POS Upload by Account Manager" report: an Account Manager
/// (or the "Not assigned" group) with its customers, or one customer.
class SalesNode {
  const SalesNode({
    required this.id,
    required this.label,
    this.rank,
    this.isUnassigned = false,
    this.currency = '',
    this.totalAmount = 0,
    this.share = 0,
    this.uploadCount = 0,
    this.customerCount = 0,
    this.topItem,
    this.topItemAmount = 0,
    this.topItemByQty,
    this.topItemQty = 0,
    this.note,
    this.customers = const [],
  });

  final String id;
  final String label;

  /// Place by total amount; null for "Not assigned" and for customers.
  final int? rank;
  final bool isUnassigned;
  final String currency;
  final double totalAmount;

  /// Percent of every upload in the period, whichever managers are shown.
  final double share;
  final int uploadCount;
  final int customerCount;
  final String? topItem;
  final double topItemAmount;
  final String? topItemByQty;

  /// Single pieces (`stock_qty`).
  final double topItemQty;

  /// Why a customer has no Account Manager.
  final String? note;
  final List<SalesNode> customers;

  SalesNode withCustomers(List<SalesNode> value) => SalesNode(
    id: id,
    label: label,
    rank: rank,
    isUnassigned: isUnassigned,
    currency: currency,
    totalAmount: totalAmount,
    share: share,
    uploadCount: uploadCount,
    customerCount: customerCount,
    topItem: topItem,
    topItemAmount: topItemAmount,
    topItemByQty: topItemByQty,
    topItemQty: topItemQty,
    note: note,
    customers: value,
  );

  static SalesNode _fromRow(Map row) => SalesNode(
    id: row['node_id'].toString(),
    label: _text(row['label']) ?? 'No name',
    rank: row['rank'] == null ? null : _number(row['rank']).toInt(),
    isUnassigned: row['row_type'] == 'unassigned',
    currency: _text(row['currency']) ?? '',
    totalAmount: _number(row['total_amount']),
    share: _number(row['share']),
    uploadCount: _number(row['upload_count']).toInt(),
    customerCount: _number(row['customer_count']).toInt(),
    topItem: _text(row['top_item']),
    topItemAmount: _number(row['top_item_amount']),
    topItemByQty: _text(row['top_item_by_qty']),
    topItemQty: _number(row['top_item_stock_qty']),
    note: _text(row['note']),
  );
}

double _number(Object? value) => switch (value) {
  num v => v.toDouble(),
  String v => double.tryParse(v.trim()) ?? 0,
  _ => 0,
};

String? _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// The managers in a report's `result`, in the server's order.
List<SalesNode> parseSalesNodes(List<dynamic> result) {
  final managers = <SalesNode>[];
  final customers = <String, List<SalesNode>>{};
  for (final row in result) {
    // Skips anything else, such as a positional total row.
    if (row is! Map || row['node_id'] == null) continue;
    final node = SalesNode._fromRow(row);
    final parent = _text(row['parent_id']);
    if (parent == null) {
      managers.add(node);
    } else {
      customers.putIfAbsent(parent, () => []).add(node);
    }
  }
  return [
    for (final manager in managers)
      manager.withCustomers(customers[manager.id] ?? const []),
  ];
}

/// Managers matching [query] by name (with every customer), else those with
/// matching customers (with only these). Customers also match by top item.
List<SalesNode> searchSalesNodes(List<SalesNode> managers, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return managers;
  bool has(String? text) => text != null && text.toLowerCase().contains(q);
  return [
    for (final manager in managers)
      if (has(manager.label))
        manager
      else if (manager.customers
              .where((c) => has(c.label) || has(c.topItem) || has(c.topItemByQty))
              .toList()
          case final found when found.isNotEmpty)
        manager.withCustomers(found),
  ];
}

/// Whether the sales of customers without a manager could put someone else in
/// first place.
bool unassignedCouldChangeFirst(List<SalesNode> managers) {
  final ranked = managers.where((m) => !m.isUnassigned).toList();
  final unassigned = managers
      .where((m) => m.isUnassigned)
      .fold<double>(0, (sum, m) => sum + m.totalAmount);
  if (unassigned <= 0 || ranked.isEmpty) return false;
  final second = ranked.length > 1 ? ranked[1].totalAmount : 0;
  return unassigned >= ranked.first.totalAmount - second;
}

/// The dashboard's one-tap periods.
enum SalesPeriod {
  thisMonth('This month'),
  lastMonth('Last month'),
  thisQuarter('This quarter'),
  thisYear('This year'),
  allTime('All time');

  const SalesPeriod(this.label);
  final String label;

  /// First and last day; both null for [allTime].
  ({DateTime? from, DateTime? to}) range(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      thisMonth => (from: DateTime(now.year, now.month), to: today),
      lastMonth => (
        from: DateTime(now.year, now.month - 1),
        to: DateTime(now.year, now.month, 0),
      ),
      thisQuarter => (
        from: DateTime(now.year, (now.month - 1) ~/ 3 * 3 + 1),
        to: today,
      ),
      thisYear => (from: DateTime(now.year), to: today),
      allTime => (from: null, to: null),
    };
  }
}
