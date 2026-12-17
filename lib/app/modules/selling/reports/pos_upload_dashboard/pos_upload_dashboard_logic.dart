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
    this.previousAmount,
    this.changeAmount,
    this.changePercent,
    this.isNew = false,
    this.top10Share,
    this.targetAmount,
    this.targetAchieved,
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

  /// The amount in the period before; null when there is no comparison.
  final double? previousAmount;
  final double? changeAmount;

  /// Null when there was nothing before: see [isNew].
  final double? changePercent;

  /// Sold now, nothing in the period before.
  final bool isNew;

  /// Managers only: percent of the manager's sales from its 10 biggest
  /// customers.
  final double? top10Share;

  /// Managers only: the Sales Person target for the period, null when none
  /// is set in ERPNext.
  final double? targetAmount;

  /// Percent of [targetAmount] reached.
  final double? targetAchieved;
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
    previousAmount: previousAmount,
    changeAmount: changeAmount,
    changePercent: changePercent,
    isNew: isNew,
    top10Share: top10Share,
    targetAmount: targetAmount,
    targetAchieved: targetAchieved,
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
    previousAmount: _maybeNumber(row['previous_amount']),
    changeAmount: _maybeNumber(row['change_amount']),
    changePercent: _maybeNumber(row['change_percent']),
    isNew: _number(row['is_new']) == 1,
    top10Share: _maybeNumber(row['top10_share']),
    targetAmount: _maybeNumber(row['target_amount']),
    targetAchieved: _maybeNumber(row['target_achieved']),
  );
}

double? _maybeNumber(Object? value) => switch (value) {
  num v => v.toDouble(),
  String v => double.tryParse(v.trim()),
  _ => null,
};

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value.trim()) : null;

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
              .where(
                (c) => has(c.label) || has(c.topItem) || has(c.topItemByQty),
              )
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
  thisMonth('This month', 'Month'),
  lastMonth('Last month', 'Month'),
  thisQuarter('This quarter', 'Quarter'),
  thisYear('This year', 'Year'),
  allTime('All time', null);

  const SalesPeriod(this.label, this.compareBy);
  final String label;

  /// The report's `compare_by`: on 1 to 17 January "This month" and "This
  /// year" are the same days, but one compares with December and the other
  /// with last January.
  final String? compareBy;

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

/// The dashboard's two lists.
enum DashboardView {
  managers('Account managers', null),
  stopped('Stopped buying', 'Stopped Buying');

  const DashboardView(this.label, this.reportView);
  final String label;

  /// The report's `view` filter; none for the first, which older app
  /// releases read too.
  final String? reportView;
}

/// The report summary's entries that carry a `key`.
Map<String, Map> summaryByKey(Object? summary) => {
  if (summary is List)
    for (final entry in summary)
      if (entry is Map && entry['key'] is String) entry['key'] as String: entry,
};

/// The period before, or why there is none.
class SalesComparison {
  const SalesComparison({
    this.from,
    this.to,
    this.previousTotal = 0,
    this.changeAmount,
    this.changePercent,
    this.note,
  });

  final DateTime? from;
  final DateTime? to;
  final double previousTotal;
  final double? changeAmount;
  final double? changePercent;

  /// Why there is no comparison, such as data starting later.
  final String? note;

  bool get available => from != null && to != null;

  static SalesComparison? fromSummary(Map? entry) {
    if (entry == null) return null;
    final from = _date(entry['from_date']);
    final to = _date(entry['to_date']);
    if (from == null || to == null) {
      return SalesComparison(note: _text(entry['value']));
    }
    return SalesComparison(
      from: from,
      to: to,
      previousTotal: _number(entry['value']),
      changeAmount: _maybeNumber(entry['change_amount']),
      changePercent: _maybeNumber(entry['change_percent']),
    );
  }
}

/// How much of all sales the 10 biggest customers bring.
typedef TopCustomersShare = ({double share, int customerCount});

TopCustomersShare? topCustomersFromSummary(Map? entry) {
  final share = _maybeNumber(entry?['value']);
  if (share == null) return null;
  return (
    share: share,
    customerCount: _number(entry?['customer_count']).toInt(),
  );
}

/// "+8.2%", "−3.0%", "New"; null when there is nothing to compare.
String? changeLabel(SalesNode node) {
  if (node.isNew) return 'New';
  final percent = node.changePercent;
  if (percent == null) return null;
  return percentChange(percent);
}

String percentChange(double percent) {
  final text = percent.abs().toStringAsFixed(1);
  if (text == '0.0') return '0.0%';
  return '${percent > 0 ? '+' : '\u2212'}$text%';
}

/// A customer who bought before and has had no POS Upload for some months.
class StoppedCustomer {
  const StoppedCustomer({
    required this.id,
    required this.label,
    this.customer,
    this.accountManager,
    this.accountManagerName = 'Not assigned',
    this.lastUpload,
    this.daysSince = 0,
    this.currency = '',
    this.totalAmount = 0,
    this.uploadCount = 0,
    this.note,
  });

  final String id;
  final String label;
  final String? customer;
  final String? accountManager;
  final String accountManagerName;
  final DateTime? lastUpload;
  final int daysSince;
  final String currency;

  /// Everything the customer bought, up to the day the report looks from.
  final double totalAmount;
  final int uploadCount;
  final String? note;
}

/// The report's "Stopped Buying" rows, largest past amount first.
List<StoppedCustomer> parseStoppedCustomers(List<dynamic> result) => [
  for (final row in result)
    if (row is Map && row['row_type'] == 'stopped' && row['node_id'] != null)
      StoppedCustomer(
        id: row['node_id'].toString(),
        label: _text(row['label']) ?? 'No name',
        customer: _text(row['customer']),
        accountManager: _text(row['account_manager']),
        accountManagerName:
            _text(row['account_manager_name']) ?? 'Not assigned',
        lastUpload: _date(row['last_upload_date']),
        daysSince: _number(row['days_since']).toInt(),
        currency: _text(row['currency']) ?? '',
        totalAmount: _number(row['total_amount']),
        uploadCount: _number(row['upload_count']).toInt(),
        note: _text(row['note']),
      ),
];

/// Customers matching [query] by name or Account Manager.
List<StoppedCustomer> searchStoppedCustomers(
  List<StoppedCustomer> customers,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return customers;
  return [
    for (final c in customers)
      if ('${c.label}\n${c.accountManagerName}\n${c.accountManager ?? ''}'
          .toLowerCase()
          .contains(q))
        c,
  ];
}

/// The day after which a stopped customer has no upload, and over how many
/// months.
typedef StoppedSince = ({DateTime? cutoff, int months});

StoppedSince? stoppedSinceFromSummary(Map? entry) => entry == null
    ? null
    : (
        cutoff: _date(entry['cutoff_date']),
        months: _number(entry['months']).toInt(),
      );

/// The targets of the managers shown that have one, and what they reached.
typedef SalesTarget = ({
  double target,
  double achievedAmount,
  double? achievedPercent,
  int managerCount,
});

SalesTarget? targetFromSummary(Map? entry) {
  final target = _maybeNumber(entry?['value']);
  if (target == null) return null;
  return (
    target: target,
    achievedAmount: _number(entry?['achieved_amount']),
    achievedPercent: _maybeNumber(entry?['achieved_percent']),
    managerCount: _number(entry?['manager_count']).toInt(),
  );
}
