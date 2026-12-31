import 'report_field.dart';
import 'report_fields_layout.dart';

/// A field where it is on the card: on its own with [kids] in it, or inside
/// another one. A field is in one place only, and nests one level deep.
class PlacedField {
  const PlacedField({
    required this.field,
    required this.shown,
    required this.label,
    required this.style,
    this.beside = false,
    this.width = 0,
    this.showWhen,
    this.kids = const [],
  });

  final ReportField field;

  /// Ticked. A field with nothing to show on a row is left out all the same.
  final bool shown;
  final bool label;
  final NestedStyle style;

  /// Whether [kids] go beside the value instead of under it.
  final bool beside;
  final int width;
  final String? showWhen;
  final List<PlacedField> kids;

  String get key => field.key;
  String get name => field.column.label;

  bool get canHold => !field.image;
  bool get canNest => !field.fixed && kids.isEmpty;

  double? get fraction => FieldCell(width: width).fraction;

  Iterable<PlacedField> get shownKids => kids.where((kid) => kid.shown);

  PlacedField copyWith({
    bool? shown,
    bool? label,
    NestedStyle? style,
    bool? beside,
    int? width,
    List<PlacedField>? kids,
  }) => PlacedField(
    field: field,
    shown: field.locked || (shown ?? this.shown),
    label: label ?? this.label,
    style: style ?? this.style,
    beside: beside ?? this.beside,
    width: width ?? this.width,
    showWhen: showWhen,
    kids: List.unmodifiable(kids ?? this.kids),
  );

  PlacedField withoutCondition() => PlacedField(
    field: field,
    shown: shown,
    label: label,
    style: style,
    beside: beside,
    width: width,
    kids: kids,
  );
}

/// The fields of a card as one tree, two levels deep: first the fields with
/// a place of their own, then the others in the user's order. Every change
/// gives a new outline.
class FieldsOutline {
  FieldsOutline(List<PlacedField> fields) : fields = List.unmodifiable(fields);

  /// [layout] with the ticks of [state]. A layout saved when a field could
  /// be nested in several cells, or nested and on its own, keeps the first
  /// cell it is nested in.
  factory FieldsOutline.of(FieldsState state, FieldsLayout layout) {
    final definition = state.definition;
    final keys = [
      for (final field in definition.fields)
        if (field.fixed) field.key,
      ...orderFields([
        for (final field in definition.fields)
          if (!field.fixed) field.key,
      ], layout),
    ];
    final nested = <String, List<NestedField>>{};
    final claimed = <String>{};
    for (final key in keys) {
      if (claimed.contains(key) || definition.field(key)!.image) continue;
      final held = [
        for (final entry in cellOf(layout, key).nested)
          if (entry.key != key &&
              !nested.containsKey(entry.key) &&
              !(definition.field(entry.key)?.fixed ?? true) &&
              claimed.add(entry.key))
            entry,
      ];
      if (held.isNotEmpty) nested[key] = held;
    }
    return FieldsOutline([
      for (final key in keys)
        if (!claimed.contains(key))
          if (definition.field(key) case final field?)
            if (cellOf(layout, key) case final cell)
              PlacedField(
                field: field,
                shown: state.shows(key),
                label: !field.image && (cell.label ?? field.labelled),
                style: cell.style ?? field.style,
                beside: cell.horizontal,
                width: cell.width,
                showWhen: cell.showWhen,
                kids: [
                  for (final entry in nested[key] ?? const <NestedField>[])
                    PlacedField(
                      field: definition.field(entry.key)!,
                      shown: entry.shown,
                      label: entry.label,
                      style: entry.style,
                    ),
                ],
              ),
    ]);
  }

  final List<PlacedField> fields;

  Iterable<PlacedField> get all =>
      fields.expand((field) => [field, ...field.kids]);

  /// Every field with its depth, as the picker lists them.
  List<({PlacedField field, int depth})> get rows => [
    for (final field in fields) ...[
      (field: field, depth: 0),
      for (final kid in field.kids) (field: kid, depth: 1),
    ],
  ];

  PlacedField? find(String key) {
    for (final field in all) {
      if (field.key == key) return field;
    }
    return null;
  }

  PlacedField? parentOf(String key) {
    for (final field in fields) {
      if (field.kids.any((kid) => kid.key == key)) return field;
    }
    return null;
  }

  /// Whether [key] is on the card: ticked, and so is the field it is in.
  bool shows(String key) =>
      (find(key)?.shown ?? false) && (parentOf(key)?.shown ?? true);

  int get _fixed => fields.where((field) => field.field.fixed).length;

  /// The fields [key] can change places with: those in the same cell, or
  /// those on their own without a set place.
  List<String> siblingsOf(String key) {
    final parent = parentOf(key);
    if (parent != null) return [for (final kid in parent.kids) kid.key];
    final own = [for (final field in fields.skip(_fixed)) field.key];
    return own.contains(key) ? own : const [];
  }

  FieldsOutline update(
    String key,
    PlacedField Function(PlacedField field) change,
  ) => FieldsOutline([
    for (final field in fields)
      if (field.key == key)
        change(field)
      else
        field.copyWith(
          kids: [
            for (final kid in field.kids) kid.key == key ? change(kid) : kid,
          ],
        ),
  ]);

  FieldsOutline _without(String key) => FieldsOutline([
    for (final field in fields)
      if (field.key != key)
        field.copyWith(
          kids: [
            for (final kid in field.kids)
              if (kid.key != key) kid,
          ],
        ),
  ]);

  FieldsOutline _insert(PlacedField moved, {String? inside, required int at}) {
    if (inside != null) {
      return update(
        inside,
        (field) => field.copyWith(kids: [...field.kids]..insert(at, moved)),
      );
    }
    return FieldsOutline([...fields]..insert(at, moved));
  }

  /// [key] [by] places down among its siblings, up when negative.
  FieldsOutline step(String key, int by) {
    final siblings = siblingsOf(key);
    final to = siblings.indexOf(key) + by;
    if (!siblings.contains(key) || to < 0 || to >= siblings.length) return this;
    final parent = parentOf(key)?.key;
    return _without(key)._insert(
      find(key)!,
      inside: parent,
      at: parent == null ? _fixed + to : to,
    );
  }

  /// [key] last inside [parent], or on its own when null: right after the
  /// field it was in, or first when that one has a place of its own.
  FieldsOutline putInside(String key, String? parent) {
    final moved = find(key);
    final old = parentOf(key);
    if (moved == null || old?.key == parent) return this;
    final rest = _without(key);
    if (parent != null) {
      final holder = rest.find(parent);
      if (!moved.canNest ||
          holder == null ||
          !holder.canHold ||
          rest.parentOf(parent) != null) {
        return this;
      }
      return rest._insert(moved, inside: parent, at: holder.kids.length);
    }
    final after = rest.fields.indexWhere((field) => field.key == old!.key) + 1;
    return rest._insert(moved, at: after < rest._fixed ? rest._fixed : after);
  }

  /// [key] dragged to row [at] of the list without it and what is in it.
  /// [depth] 1 asks for a place inside the field above. Between the fields
  /// with a place of their own nothing can be on its own, so there it goes
  /// inside too.
  FieldsOutline drop(String key, int at, int depth) {
    final moved = find(key);
    if (moved == null || moved.field.fixed) return this;
    final rest = _without(key);
    final rows = rest.rows;
    final row = at.clamp(0, rows.length);
    final above = rows.take(row).where((row) => row.depth == 0).length;
    final kidsAbove =
        row -
        (rows.take(row).toList()).lastIndexWhere((row) => row.depth == 0) -
        1;
    final between = above < rest._fixed;
    if (moved.canNest && above > 0 && (depth > 0 || between)) {
      final holder = rest.fields[above - 1];
      if (holder.canHold) {
        return rest._insert(moved, inside: holder.key, at: kidsAbove);
      }
      if (between) return this;
    }
    return rest._insert(moved, at: between ? rest._fixed : above);
  }

  /// Whether any field on the card has its label.
  bool get labelled => fields.any(
    (field) =>
        field.shown && (field.label || field.shownKids.any((kid) => kid.label)),
  );

  /// Without any label, or with those of [start].
  FieldsOutline withLabels(bool on, FieldsOutline start) {
    bool label(PlacedField field) =>
        on && (start.find(field.key)?.label ?? field.field.labelled);
    return FieldsOutline([
      for (final field in fields)
        field.copyWith(
          label: label(field),
          kids: [for (final kid in field.kids) kid.copyWith(label: label(kid))],
        ),
    ]);
  }

  /// This outline as a layout. Whether a field on its own shows is not part
  /// of it: [ReportFieldsController] keeps that.
  FieldsLayout toLayout(int columns) => (
    order: List.unmodifiable([
      for (final field in all)
        if (!field.field.fixed) field.key,
    ]),
    columns: columns,
    cells: Map.unmodifiable({
      for (final field in fields)
        if (FieldCell(
              nested: List.unmodifiable([
                for (final kid in field.kids)
                  NestedField(
                    key: kid.key,
                    style: kid.style,
                    label: kid.label,
                    shown: kid.shown,
                  ),
              ]),
              horizontal: field.beside,
              width: field.width,
              showWhen: field.showWhen,
              label: field.field.image || field.label == field.field.labelled
                  ? null
                  : field.label,
              style: field.style == field.field.style ? null : field.style,
            )
            case final cell when !cell.isDefault)
          field.key: cell,
    }),
  );
}

/// What [layout] is when none of its fields has a label.
FieldsLayout withoutLabels(
  ReportFieldsDefinition definition,
  FieldsLayout layout,
) {
  final outline = FieldsOutline.of((
    definition: definition,
    snapshot: emptyFieldsSnapshot,
    binding: false,
    sessionOnly: true,
    resetting: false,
    retrying: false,
    pendingKeys: const {},
  ), layout);
  return outline.withLabels(false, outline).toLayout(layout.columns);
}
