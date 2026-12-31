import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/item_image.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_fields.dart';

/// Item Names that say the same are shown once.
bool sameItemName(String? a, String? b) {
  String plain(String? name) =>
      (name ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return plain(a) == plain(b);
}

/// Text so large that figures go below what they belong to.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.15;

/// So large that a name and its value may not fit on one line.
bool _isHugeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.5;

TextStyle? _nameStyle(BuildContext context) => Theme.of(
  context,
).textTheme.bodySmall?.copyWith(color: context.scheme.textMuted);

TextStyle? _valueStyle(BuildContext context, NestedStyle style) {
  final text = Theme.of(context).textTheme;
  final scheme = context.scheme;
  return switch (style) {
    NestedStyle.normal => text.bodySmall?.copyWith(color: scheme.text),
    NestedStyle.secondary => text.bodySmall?.copyWith(color: scheme.textMuted),
    NestedStyle.bold => text.titleSmall?.copyWith(color: scheme.text),
  };
}

/// '[label]  [value]', or the value alone when its label is hidden. A screen
/// reader names it either way.
class PackingField extends StatelessWidget {
  const PackingField(
    this.label,
    this.value, {
    super.key,
    required this.labelled,
    this.style = NestedStyle.normal,
    this.inline = false,
  });

  PackingField.of(
    PlacedField field,
    PackingValues values, {
    super.key,
    this.inline = false,
  }) : label = field.name,
       value = values[field.key] ?? '',
       labelled = field.label,
       style = field.style;

  final String label;
  final String value;
  final bool labelled;
  final NestedStyle style;

  /// Among others on a line, as wide as it is.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final shown = Text(
      value,
      style: _valueStyle(context, style),
      semanticsLabel: labelled ? null : '$label $value',
    );
    if (!labelled) return shown;
    final name = ConstrainedBox(
      // The values under each other start at the same place.
      constraints: BoxConstraints(
        minWidth: inline ? 0 : MediaQuery.textScalerOf(context).scale(68),
      ),
      child: Text(label, style: _nameStyle(context)),
    );
    if (inline || _isHugeText(context)) {
      return Wrap(
        spacing: inline ? AppSpace.s1 : AppSpace.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [name, shown],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        name,
        const SizedBox(width: AppSpace.s1),
        Expanded(child: shown),
      ],
    );
  }
}

/// The Item Code with the fields inside it, then those on their own.
class PackingLines extends StatelessWidget {
  const PackingLines({super.key, required this.outline, required this.values});

  final FieldsOutline outline;
  final PackingValues values;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final field in outline.fields)
        if (field.key == 'item_code' || !field.field.fixed) ..._cell(field),
    ],
  );

  List<Widget> _cell(PlacedField field) {
    final own = field.shown && (values[field.key] ?? '').isNotEmpty;
    // A hidden field takes what is inside with it; one that is only empty on
    // this row does not.
    final kids = field.shown
        ? packingKids(field, values)
        : const <PlacedField>[];
    if (field.beside && own && kids.isNotEmpty) {
      return [
        Wrap(
          spacing: AppSpace.s3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final one in [field, ...kids])
              PackingField.of(one, values, inline: true),
          ],
        ),
      ];
    }
    return [
      if (own) PackingField.of(field, values),
      for (final kid in kids) PackingField.of(kid, values),
    ];
  }
}

/// A quantity with the fields inside it, such as its UOM, under or,
/// [inline], beside its label.
class PackingFigure extends StatelessWidget {
  const PackingFigure({
    super.key,
    required this.field,
    required this.values,
    this.label,
    this.small = false,
    this.inline = false,
  });

  final PlacedField field;
  final PackingValues values;

  /// In place of the field's own.
  final String? label;

  /// Does not lead what it is with.
  final bool small;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final label = this.label ?? field.name;
    final value = values[field.key] ?? '';
    final name = Text(label, style: _nameStyle(context));
    final bold = field.style == NestedStyle.bold;
    final own = Text(
      value,
      style: (small || !bold ? text.bodySmall : text.titleMedium)?.copyWith(
        color: field.style == NestedStyle.secondary
            ? scheme.textMuted
            : scheme.text,
        fontWeight: !bold
            ? null
            : small
            ? FontWeight.w600
            : FontWeight.w700,
      ),
      semanticsLabel: field.label ? null : '$label $value',
    );
    final kids = [
      for (final kid in packingKids(field, values))
        PackingField.of(kid, values, inline: true),
    ];
    if (inline) {
      return Wrap(
        spacing: AppSpace.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [if (field.label) name, own, ...kids],
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (field.label) name,
          if (field.beside && kids.length == 1)
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: AppSpace.s1,
              children: [
                own,
                Flexible(child: kids.single),
              ],
            )
          else if (field.beside)
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s1,
              children: [own, ...kids],
            )
          else ...[
            own,
            ...kids,
          ],
        ],
      ),
    );
  }
}

/// The Invoice Serial Number of the items below it with the fields inside
/// it: '1. Card Holder 6 Slot', the Item Name of that POS Upload line.
class PackingSerialHeading extends StatelessWidget {
  const PackingSerialHeading({
    super.key,
    required this.outline,
    required this.values,
  });

  final FieldsOutline outline;

  /// Of the items below it together; the serial is '0' for rows without one.
  final PackingValues values;

  @override
  Widget build(BuildContext context) {
    final field = outline.find('serial')!;
    final serial = values['serial'] ?? '0';
    final hasSerial = serial != '0';
    final kids = [
      for (final kid in packingKids(field, values))
        if (hasSerial || kid.key != 'pos_name') kid,
    ];
    // The name makes one line with its number.
    final name = field.beside
        ? kids.where((kid) => kid.key == 'pos_name').firstOrNull
        : null;
    final rest = [
      for (final kid in kids)
        if (kid != name) kid,
    ];
    final labels = [
      if (field.label) field.name,
      if (name != null && name.label) name.name,
    ];
    final nameText = name == null ? '' : values[name.key]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasSerial && labels.isNotEmpty)
          Text(labels.join('. '), style: _nameStyle(context)),
        Semantics(
          header: true,
          child: !hasSerial
              ? Text(
                  'No invoice serial',
                  style: _valueStyle(context, NestedStyle.bold),
                )
              : name == null || name.style == field.style
              ? Text(
                  [serial, if (name != null) nameText].join('. '),
                  style: _valueStyle(context, field.style),
                )
              : Text.rich(
                  TextSpan(
                    text: '$serial. ',
                    children: [
                      TextSpan(
                        text: nameText,
                        style: _valueStyle(context, name.style),
                      ),
                    ],
                  ),
                  style: _valueStyle(context, field.style),
                ),
        ),
        if (rest.isNotEmpty)
          if (field.beside)
            Wrap(
              spacing: AppSpace.s3,
              children: [
                for (final kid in rest)
                  PackingField.of(kid, values, inline: true),
              ],
            )
          else
            for (final kid in rest) PackingField.of(kid, values),
      ],
    );
  }
}

/// What is inside a [PackingSerialHeading]: indented behind a line.
class PackingNested extends StatelessWidget {
  const PackingNested({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
    child: Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s3,
        AppSpace.s2,
        0,
        AppSpace.s2,
      ),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: context.scheme.borderStrong, width: 2),
        ),
      ),
      child: child,
    ),
  );
}

/// One item of a case: its image, codes and quantity.
class PackingItemBody extends StatelessWidget {
  const PackingItemBody({
    super.key,
    required this.outline,
    required this.values,
    required this.image,
    this.showQty = true,
    this.trailing,
  });

  final FieldsOutline outline;
  final PackingValues values;
  final Widget image;
  final bool showQty;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final field = outline.find('qty')!;
    // With large text the quantity goes below, so that codes stay whole.
    final below = showQty && isLargeText(context);
    final qty = PackingFigure(field: field, values: values, inline: below);
    final trailing = this.trailing ?? const SizedBox.shrink();
    return PackingNested(
      child: Row(
        children: [
          if (outline.find('image')!.shown) ...[
            image,
            const SizedBox(width: AppSpace.s3),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PackingLines(outline: outline, values: values),
                if (below)
                  Row(
                    children: [
                      Expanded(child: qty),
                      trailing,
                    ],
                  ),
              ],
            ),
          ),
          if (showQty && !below) ...[const SizedBox(width: AppSpace.s3), qty],
          if (!below) trailing,
        ],
      ),
    );
  }
}

/// The example over the Fields list.
Widget packingSlipFieldsPreview(
  BuildContext context,
  FieldsOutline outline,
  int columns,
) => Material(
  color: context.scheme.fg,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        color: context.scheme.subtle,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s4,
          vertical: AppSpace.s2,
        ),
        child: PackingSerialHeading(
          outline: outline,
          values: packingSlipExample,
        ),
      ),
      const Divider(height: 1),
      PackingItemBody(
        outline: outline,
        values: packingSlipExample,
        image: ItemThumbnail(
          imageUrl: null,
          itemCode: packingSlipExample['item_code']!,
          itemName: packingSlipExample['item_name']!,
          size: 48,
        ),
      ),
    ],
  ),
);
