// lib/app/shared/item_sheet/target_rack_suggestions.dart
//
// Suggested target racks: the racks that already hold the item in the
// target warehouse, so a floor user moving stock knows where to put it
// without asking. The rows come from the Stock Balance report with
// dimension-wise stock (the same call the source rack uses), so this works
// on ERPNext v15 and v16 alike.
//
// Batches are not considered: the Stock Balance report has no batch filter
// (a `batch_no` filter is ignored; checked on v16 staging, 12 December 2026)
// and v16 keeps batches in Serial and Batch Bundles rather than on the
// ledger row, so "which rack holds this batch" has no cheap, reliable answer.

/// One rack the item could go to.
class TargetRackSuggestion {
  const TargetRackSuggestion({required this.rack, required this.qty});

  /// The Rack name, as the user would scan it.
  final String rack;

  /// The item's balance in this rack today (all batches).
  final double qty;

  @override
  bool operator ==(Object other) =>
      other is TargetRackSuggestion && other.rack == rack && other.qty == qty;

  @override
  int get hashCode => Object.hash(rack, qty);

  @override
  String toString() => 'TargetRackSuggestion($rack, $qty)';
}

/// Fetches Stock Balance rack rows for one item: `{rack, qty, warehouse?}`.
typedef RackRowsFetcher = Future<List<Map<String, dynamic>>> Function({
  required String itemCode,
  String? warehouse,
});

/// How many suggestions the item sheet shows.
const targetRackSuggestionLimit = 5;

/// Ranks the racks holding the item: larger balance first, then the rack
/// name so the order is stable. A rack must hold stock today; rows the
/// report placed in a warehouse other than [warehouse] are skipped.
List<TargetRackSuggestion> rankTargetRackSuggestions(
  List<Map<String, dynamic>> rows, {
  String? warehouse,
}) {
  final totals = <String, double>{};
  for (final row in rows) {
    final rack = (row['rack'] ?? '').toString().trim();
    if (rack.isEmpty) continue;
    final reported = row['warehouse'];
    if (warehouse != null && reported is String && reported.isNotEmpty &&
        reported != warehouse) {
      continue;
    }
    final raw = row['bal_qty'] ?? row['qty'];
    final qty = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
    totals[rack] = (totals[rack] ?? 0) + qty;
  }
  final list = [
    for (final e in totals.entries)
      if (e.value > 0) TargetRackSuggestion(rack: e.key, qty: e.value),
  ];
  list.sort((a, b) {
    final byQty = b.qty.compareTo(a.qty);
    return byQty != 0 ? byQty : a.rack.compareTo(b.rack);
  });
  return list;
}

/// The suggestions to show: [ranked] without the rack the stock is leaving
/// ([sourceRack]) — moving it back there changes nothing — cut to [limit].
List<TargetRackSuggestion> visibleTargetRackSuggestions(
  List<TargetRackSuggestion> ranked, {
  String? sourceRack,
  int limit = targetRackSuggestionLimit,
}) {
  final source = sourceRack?.trim() ?? '';
  return ranked
      .where((s) => source.isEmpty || s.rack != source)
      .take(limit)
      .toList();
}

/// Loads and caches the rack rows behind the suggestions.
///
/// One sheet session asks at most once per item + warehouse; later calls
/// reuse the answer. A failed or empty lookup gives no suggestions and is
/// not cached, so the next refresh asks again.
class TargetRackSuggestionLoader {
  TargetRackSuggestionLoader(this._fetch);

  final RackRowsFetcher _fetch;
  final _cache = <String, List<Map<String, dynamic>>>{};

  void clear() => _cache.clear();

  /// Ranked suggestions for [itemCode] in [warehouse] (any warehouse when
  /// null or blank).
  Future<List<TargetRackSuggestion>> load({
    required String itemCode,
    String? warehouse,
  }) async {
    final item = itemCode.trim();
    if (item.isEmpty) return const [];
    final wh = warehouse?.trim().isEmpty ?? true ? null : warehouse!.trim();
    final key = '$item\u0000${wh ?? ''}';
    try {
      var rows = _cache[key];
      if (rows == null) {
        rows = await _fetch(itemCode: item, warehouse: wh);
        // The report call answers [] on a network error too: keep only real
        // answers so the next refresh asks again.
        if (rows.isNotEmpty) _cache[key] = rows;
      }
      return rankTargetRackSuggestions(rows, warehouse: wh);
    } catch (_) {
      return const [];
    }
  }
}
