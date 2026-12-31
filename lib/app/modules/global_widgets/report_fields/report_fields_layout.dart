import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';

import '../../../data/services/database_service.dart';
import 'report_field.dart';
import 'report_fields_controller.dart';
import 'report_fields_store.dart';

/// A field shown inside another field's cell: which one, how it is written,
/// whether its label goes in front of the value, and whether it shows.
class NestedField {
  const NestedField({
    required this.key,
    required this.style,
    required this.label,
    this.shown = true,
  });

  final String key;
  final NestedStyle style;
  final bool label;
  final bool shown;

  @override
  bool operator ==(Object other) =>
      other is NestedField &&
      other.key == key &&
      other.style == style &&
      other.label == label &&
      other.shown == shown;

  @override
  int get hashCode => Object.hash(key, style, label, shown);

  @override
  String toString() => 'NestedField($key, $style, $label, $shown)';
}

/// The settings of one field's cell: the fields nested in it, whether they
/// run beside the value instead of under it, the share of the line the cell
/// takes, the field that must have a value on the row for the cell to show,
/// and the field's own label and text where they are not its usual ones.
class FieldCell {
  const FieldCell({
    this.nested = const [],
    this.horizontal = false,
    this.width = 0,
    this.showWhen,
    this.label,
    this.style,
  });

  /// The widths on offer, in percent of the line; 0 leaves it to the layout.
  static const widths = [0, 25, 33, 50, 67, 75, 100];

  final List<NestedField> nested;
  final bool horizontal;
  final int width;
  final String? showWhen;
  final bool? label;
  final NestedStyle? style;

  bool get isDefault =>
      nested.isEmpty &&
      !horizontal &&
      width == 0 &&
      showWhen == null &&
      label == null &&
      style == null;

  /// [width] as a share of the line, null when the layout decides.
  double? get fraction => switch (width) {
    0 => null,
    33 => 1 / 3,
    67 => 2 / 3,
    _ => width / 100,
  };

  FieldCell copyWith({
    List<NestedField>? nested,
    bool? horizontal,
    int? width,
  }) => FieldCell(
    nested: nested == null ? this.nested : List.unmodifiable(nested),
    horizontal: horizontal ?? this.horizontal,
    width: width ?? this.width,
    showWhen: showWhen,
    label: label,
    style: style,
  );

  Map<String, Object?> toJson() => {
    'nested': [
      for (final field in nested)
        {
          'key': field.key,
          'style': field.style.name,
          'label': field.label,
          if (!field.shown) 'shown': false,
        },
    ],
    'horizontal': horizontal,
    'width': width,
    'showWhen': showWhen,
    'label': ?label,
    'style': ?style?.name,
  };

  /// The cell [stored] describes; anything it gets wrong falls back to the
  /// default for that setting.
  static FieldCell fromJson(Object? stored) {
    if (stored is! Map) return const FieldCell();
    final nested = stored['nested'];
    final width = stored['width'];
    final showWhen = stored['showWhen'];
    final label = stored['label'];
    final seen = <String>{};
    return FieldCell(
      nested: List.unmodifiable([
        if (nested is List)
          for (final field in nested)
            if (field is Map)
              if (field['key'] case final String key when seen.add(key))
                NestedField(
                  key: key,
                  style: NestedStyle.values.firstWhere(
                    (style) => style.name == field['style'],
                    orElse: () => NestedStyle.secondary,
                  ),
                  label: field['label'] == true,
                  shown: field['shown'] != false,
                ),
      ]),
      horizontal: stored['horizontal'] == true,
      width: width is int && widths.contains(width) ? width : 0,
      showWhen: showWhen is String ? showWhen : null,
      label: label is bool ? label : null,
      style: NestedStyle.values.asNameMap()[stored['style']],
    );
  }
}

/// How the picked fields are laid out. [order] lists the movable field keys
/// first to last, empty for the definition's own order. [columns] is the
/// number of fields per line, 0 to fit as many as the width allows. [cells]
/// holds the settings of the fields that have any, by field key.
typedef FieldsLayout = ({
  List<String> order,
  int columns,
  Map<String, FieldCell> cells,
});

const FieldsLayout defaultFieldsLayout = (
  order: <String>[],
  columns: 0,
  cells: <String, FieldCell>{},
);

/// The cell settings of [key], the defaults when it has none.
FieldCell cellOf(FieldsLayout layout, String key) =>
    layout.cells[key] ?? const FieldCell();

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

/// The order, column count and cell settings that go with a
/// [ReportFieldsController].
///
/// It follows that controller's owner: the layout is kept per site and user
/// next to the field choices, and only for the session when those are.
class ReportFieldsLayoutController {
  ReportFieldsLayoutController({
    required this.fields,
    required DatabaseService? database,
    this.columnChoices = const [0, 1, 2, 3, 4],
    this.defaults = defaultFieldsLayout,
    FieldsLayout Function()? initial,
  }) : _database = database,
       _initial = initial;

  factory ReportFieldsLayoutController.forReport(
    ReportFieldsController fields, {
    FieldsLayout defaults = defaultFieldsLayout,
    List<int> columnChoices = const [0, 1, 2, 3, 4],
    FieldsLayout Function()? initial,
  }) => ReportFieldsLayoutController(
    fields: fields,
    defaults: defaults,
    columnChoices: columnChoices,
    initial: initial,
    database:
        Get.isRegistered<ReportFieldsStore>() &&
            Get.isRegistered<DatabaseService>()
        ? Get.find<DatabaseService>()
        : null,
  );

  final ReportFieldsController fields;
  final DatabaseService? _database;

  /// The column counts on offer; 0 is "Auto". Empty where the card has no
  /// columns, so that a field has no width either.
  final List<int> columnChoices;

  /// The layout before the user changes anything, and after a reset.
  final FieldsLayout defaults;

  /// What a user without a saved layout starts with, if not [defaults]: a
  /// choice made before the screen had this picker.
  final FieldsLayout Function()? _initial;

  FieldsLayout get _start => _initial?.call() ?? defaults;

  late final layout = Rx<FieldsLayout>(_start);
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
    layout.value = _start;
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
    if (stored == null) return _start;
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! Map) return defaults;
      final order = decoded['order'];
      final columns = decoded['columns'];
      final cells = decoded['cells'];
      return (
        order: List.unmodifiable([
          if (order is List)
            for (final key in order)
              if (key is String) key,
        ]),
        columns: columns is int && columnChoices.contains(columns)
            ? columns
            : 0,
        // A layout saved before cells existed keeps the default cells.
        cells: cells is! Map
            ? defaults.cells
            : Map.unmodifiable({
                for (final MapEntry(:key, :value) in cells.entries)
                  if (key is String && !FieldCell.fromJson(value).isDefault)
                    key: FieldCell.fromJson(value),
              }),
      );
    } on FormatException {
      return defaults;
    }
  }

  /// Records [order], every movable field key first to last.
  void setOrder(List<String> order) => _apply((
    order: List.unmodifiable(order),
    columns: layout.value.columns,
    cells: layout.value.cells,
  ));

  void setColumns(int columns) {
    if (!columnChoices.contains(columns)) return;
    _apply((
      order: layout.value.order,
      columns: columns,
      cells: layout.value.cells,
    ));
  }

  /// Records [next], order, columns and cells at once.
  void setLayout(FieldsLayout next) => _apply(next);

  /// Records the settings of [key]'s cell; the defaults drop the entry.
  void setCell(String key, FieldCell cell) => _apply((
    order: layout.value.order,
    columns: layout.value.columns,
    cells: Map.unmodifiable({
      for (final entry in layout.value.cells.entries)
        if (entry.key != key) entry.key: entry.value,
      if (!cell.isDefault) key: cell,
    }),
  ));

  void reset() => _apply(defaults);

  void _apply(FieldsLayout next) {
    if (_disposed) return;
    final value = _encode(next);
    if (_encode(layout.value) == value) return;
    _edits++;
    layout.value = next;
    final scope = _scope;
    final database = _database;
    if (scope == null || database == null) return;
    final generation = _generation;
    final key = configKey(fields.state.value.definition.id, scope);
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

  static String _encode(FieldsLayout layout) => jsonEncode({
    'order': layout.order,
    'columns': layout.columns,
    'cells': {
      for (final entry in layout.cells.entries) entry.key: entry.value.toJson(),
    },
  });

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
