import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';

import '../../../data/services/database_service.dart';
import 'report_field.dart';
import 'report_fields_controller.dart';
import 'report_fields_store.dart';

/// How the picked fields are laid out. [order] lists the movable field keys
/// first to last, empty for the definition's own order. [columns] is the
/// number of fields per line, 0 to fit as many as the width allows.
typedef FieldsLayout = ({List<String> order, int columns});

const FieldsLayout defaultFieldsLayout = (order: <String>[], columns: 0);

/// [keys] in the layout's order. Keys the saved order does not know, such as
/// a field added in a later release, keep their place after the known ones.
List<String> orderFields(Iterable<String> keys, FieldsLayout layout) {
  if (layout.order.isEmpty) return keys.toList();
  final rank = {for (final (index, key) in layout.order.indexed) key: index};
  final known = [
    for (final key in keys)
      if (rank.containsKey(key)) key,
  ]..sort((a, b) => rank[a]!.compareTo(rank[b]!));
  return [
    ...known,
    for (final key in keys)
      if (!rank.containsKey(key)) key,
  ];
}

/// The order and column count that go with a [ReportFieldsController].
///
/// It follows that controller's owner: the layout is kept per site and user
/// next to the field choices, and only for the session when those are.
class ReportFieldsLayoutController {
  ReportFieldsLayoutController({
    required this.fields,
    required DatabaseService? database,
    this.columnChoices = const [0, 1, 2, 3, 4],
  }) : _database = database;

  factory ReportFieldsLayoutController.forReport(
    ReportFieldsController fields,
  ) => ReportFieldsLayoutController(
    fields: fields,
    database:
        Get.isRegistered<ReportFieldsStore>() &&
            Get.isRegistered<DatabaseService>()
        ? Get.find<DatabaseService>()
        : null,
  );

  final ReportFieldsController fields;
  final DatabaseService? _database;

  /// The column counts on offer; 0 is "Auto".
  final List<int> columnChoices;

  final layout = Rx<FieldsLayout>(defaultFieldsLayout);
  final saveFailed = false.obs;

  StreamSubscription<FieldsState>? _watch;
  FieldsScope? _scope;
  Future<void> _writes = Future.value();
  var _generation = 0;
  var _edits = 0;
  var _disposed = false;

  static String configKey(String id, FieldsScope scope) =>
      ScopedReportFieldsStore.configKey('${id}_layout', scope);

  void bind() {
    if (_disposed) return;
    _watch ??= fields.state.listen((_) => _sync());
    _sync();
  }

  void _sync() {
    final scope = fields.scope;
    if (_disposed || scope == _scope) return;
    _scope = scope;
    final generation = ++_generation;
    layout.value = defaultFieldsLayout;
    saveFailed.value = false;
    final database = _database;
    if (scope == null || database == null) return;
    final edits = _edits;
    final key = configKey(fields.state.value.definition.id, scope);
    unawaited(() async {
      final String? stored;
      try {
        stored = await database.getConfig(key);
      } catch (_) {
        return; // The defaults stay; the next change saves over it.
      }
      if (_disposed || generation != _generation || edits != _edits) return;
      layout.value = _decode(stored);
    }());
  }

  FieldsLayout _decode(String? stored) {
    if (stored == null) return defaultFieldsLayout;
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! Map) return defaultFieldsLayout;
      final order = decoded['order'];
      final columns = decoded['columns'];
      return (
        order: List.unmodifiable([
          if (order is List)
            for (final key in order)
              if (key is String) key,
        ]),
        columns: columns is int && columnChoices.contains(columns)
            ? columns
            : 0,
      );
    } on FormatException {
      return defaultFieldsLayout;
    }
  }

  /// Records [order], every movable field key first to last.
  void setOrder(List<String> order) =>
      _apply((order: List.unmodifiable(order), columns: layout.value.columns));

  void setColumns(int columns) {
    if (!columnChoices.contains(columns)) return;
    _apply((order: layout.value.order, columns: columns));
  }

  void reset() => _apply(defaultFieldsLayout);

  void _apply(FieldsLayout next) {
    if (_disposed) return;
    final current = layout.value;
    if (current.columns == next.columns &&
        _sameOrder(current.order, next.order)) {
      return;
    }
    _edits++;
    layout.value = next;
    final scope = _scope;
    final database = _database;
    if (scope == null || database == null) return;
    final generation = _generation;
    final key = configKey(fields.state.value.definition.id, scope);
    final value = jsonEncode({'order': next.order, 'columns': next.columns});
    _writes = _writes.then((_) async {
      var failed = false;
      try {
        await database.saveConfig(key, value);
      } catch (_) {
        failed = true;
      }
      if (!_disposed && generation == _generation) saveFailed.value = failed;
    });
  }

  static bool _sameOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_watch?.cancel());
    // As with the fields controller: let the Obx children unsubscribe first.
    scheduleMicrotask(() {
      layout.close();
      saveFailed.close();
    });
  }
}
