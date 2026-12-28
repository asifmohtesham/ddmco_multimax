import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';

/// The picked fields of [item], laid out as the Fields picker says.
class _ItemFields {
  const _ItemFields(this.item, this.fields, this.layout);

  final PosUploadItem item;
  final FieldsState fields;
  final FieldsLayout layout;

  String label(String key) => fields.label(key) ?? posUploadItemLabels[key]!;
  String value(String key) => posUploadItemFieldValue(key, item);

  /// A cell with a condition shows only on rows where that field has a value.
  bool applies(String key) {
    final condition = cellOf(layout, key).showWhen;
    return condition == null ||
        !posUploadItemLabels.containsKey(condition) ||
        value(condition) != '—';
  }

  /// The fields nested in [key]'s cell. One without its label is left out on
  /// rows where it has no value.
  List<_Nested> nested(String key) => [
    for (final entry in cellOf(layout, key).nested)
      if (posUploadItemLabels.containsKey(entry.key))
        if (entry.label || value(entry.key) != '—')
          (
            key: entry.key,
            label: entry.label ? label(entry.key) : null,
            value: value(entry.key),
            style: entry.style,
          ),
  ];
}

/// The name of a line with the fields nested in it (Ref Code by default).
class PosUploadItemTitle extends StatelessWidget {
  const PosUploadItemTitle({
    super.key,
    required this.item,
    required this.fields,
    required this.layout,
  });

  final PosUploadItem item;
  final FieldsState fields;
  final FieldsLayout layout;

  @override
  Widget build(BuildContext context) {
    final nested = _ItemFields(item, fields, layout).nested('item_name');
    final title = Text(
      item.itemName,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    if (nested.isEmpty) return title;
    return _NestedLayout(
      horizontal: cellOf(layout, 'item_name').horizontal,
      children: [
        title,
        for (final entry in nested) _NestedText(entry, owner: 'item_name'),
      ],
    );
  }
}

/// An opened line: how far it is, the fields picked in Fields, its invoice
/// serial and its Packing Slip rows.
class PosUploadLineDetail extends StatelessWidget {
  const PosUploadLineDetail({
    super.key,
    required this.item,
    required this.fields,
    required this.layout,
    required this.serial,
    required this.progress,
    required this.slipRows,
  });

  final PosUploadItem item;
  final FieldsState fields;
  final FieldsLayout layout;
  final String? serial;

  /// Null without a Delivery Note.
  final Widget? progress;
  final List<PsItemEntry> slipRows;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = _ItemFields(item, fields, layout);
    final stats = [
      for (final key in orderFields(posUploadItemStatKeys, layout))
        if (fields.shows(key) && data.applies(key)) key,
    ];
    final columns = layout.columns;
    final sized =
        columns != 0 || stats.any((key) => cellOf(layout, key).width != 0);
    Widget stat(String key) => _Stat(
      key: ValueKey(('stat', key)),
      label: data.label(key),
      value: data.value(key),
      highlight: key == 'amount',
      nested: data.nested(key),
      horizontal: cellOf(layout, key).horizontal,
    );
    final serial = this.serial ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?progress,
        if (progress != null && stats.isNotEmpty) const SizedBox(height: 12),
        if (stats.isNotEmpty)
          if (!sized)
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: stats.length > 1
                    ? WrapAlignment.spaceBetween
                    : WrapAlignment.start,
                spacing: 16,
                runSpacing: 8,
                children: [for (final key in stats) stat(key)],
              ),
            )
          else
            // Cells of a set width: the column count's equal share of
            // the line, or the cell's own share. Long text wraps in its
            // cell, and a cell that does not fit starts a new line.
            LayoutBuilder(
              builder: (context, box) {
                const gap = 16.0;
                final line = box.maxWidth;
                double? width(String key) {
                  final share =
                      cellOf(layout, key).fraction ??
                      (columns == 0 ? null : 1 / columns);
                  if (share == null) return null;
                  // Rounded down so shares that add up to a line fit it.
                  final exact = (line + gap) * share - gap;
                  return ((exact * 100).floor() / 100).clamp(0.0, line);
                }

                return SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: gap,
                    runSpacing: 8,
                    children: [
                      for (final key in stats)
                        if (width(key) case final cellWidth?)
                          SizedBox(width: cellWidth, child: stat(key))
                        else
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: line),
                            child: stat(key),
                          ),
                    ],
                  ),
                );
              },
            ),

        if (serial.isNotEmpty) ...[
          const SizedBox(height: 10),
          _InfoChip(
            icon: Icons.tag,
            label: '#$serial',
            backgroundColor: cs.secondaryContainer,
            foregroundColor: cs.onSecondaryContainer,
            tooltip: 'Invoice serial: $serial',
          ),
        ],
        if (slipRows.isNotEmpty) _SlipRows(slipRows),
      ],
    );
  }
}

/// The Packing Slip rows of a line.
class _SlipRows extends StatelessWidget {
  const _SlipRows(this.entries);

  final List<PsItemEntry> entries;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < entries.length; i++) ...[
            if (i > 0) const Divider(height: 16, thickness: 0.5),
            _row(context, entries[i]),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, PsItemEntry entry) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final psItem = entry.item;

    final caseLabel = entry.isDraft
        ? '${entry.caseLabel} · Draft'
        : entry.caseLabel;

    final subParts = <String>[psItem.itemCode];
    if (psItem.customVariantOf != null && psItem.customVariantOf!.isNotEmpty) {
      subParts.add(psItem.customVariantOf!);
    }
    if (psItem.customCountryOfOrigin != null &&
        psItem.customCountryOfOrigin!.isNotEmpty) {
      subParts.add(psItem.customCountryOfOrigin!);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Case chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            caseLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Item name + qty
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                psItem.itemName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              PosUploadFormController.fmtQty(psItem.qty),
              style: theme.textTheme.bodyMedium?.copyWith(color: cs.tertiary),
            ),
          ],
        ),
        // Subline: code · variant · country
        Text(
          subParts.join(' · '),
          style: theme.textTheme.labelSmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Whether a line is in the Stock Entry that delivers the order.
class PosUploadMatchStatus extends StatelessWidget {
  const PosUploadMatchStatus({
    super.key,
    required this.loading,
    required this.serial,
  });

  final bool loading;

  /// Null when the line was not found; empty when it was, without a serial.
  final String? serial;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (icon, label, color) = switch (serial) {
      _ when loading => (
        Icons.hourglass_top,
        'Checking…',
        isDark ? AppColors.orange300 : AppColors.orange700,
      ),
      null => (
        Icons.cancel_outlined,
        'Not found',
        isDark ? AppColors.red300 : AppColors.red700,
      ),
      '' => (
        Icons.check_circle_outline,
        'Matched – no serial',
        isDark ? AppColors.cyan300 : AppColors.cyan700,
      ),
      _ => (
        Icons.check_circle,
        'Matched',
        isDark ? AppColors.green300 : AppColors.green700,
      ),
    };
    return Row(
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final String? tooltip;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(icon, size: 13, color: foregroundColor);

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: chip) : chip;
  }
}

/// A field nested in another field's cell, ready to draw: its label when
/// the picker asks for one, its value and how to write it.
typedef _Nested = ({
  String key,
  String? label,
  String value,
  NestedStyle style,
});

/// A cell's own value followed by its nested fields: under it, or beside it
/// (wrapping when the line is too short).
class _NestedLayout extends StatelessWidget {
  const _NestedLayout({required this.horizontal, required this.children});

  final bool horizontal;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => horizontal
      ? Wrap(
          spacing: 8,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        );
}

class _NestedText extends StatelessWidget {
  _NestedText(this.nested, {required String owner})
    : super(key: ValueKey(('nested', owner, nested.key)));

  final _Nested nested;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final style = switch (nested.style) {
      NestedStyle.normal => theme.textTheme.bodyMedium,
      NestedStyle.secondary => theme.textTheme.bodySmall?.copyWith(
        color: cs.onSurfaceVariant,
      ),
      NestedStyle.bold => theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    };
    final label = nested.label;
    if (label == null) return Text(nested.value, style: style);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          TextSpan(text: nested.value),
        ],
      ),
      style: style,
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final List<_Nested> nested;
  final bool horizontal;
  const _Stat({
    super.key,
    required this.label,
    required this.value,
    this.highlight = false,
    this.nested = const [],
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final own = Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: highlight ? cs.tertiary : null,
      ),
    );
    final owner = (key as ValueKey?)?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        if (nested.isEmpty)
          own
        else
          _NestedLayout(
            horizontal: horizontal,
            children: [
              own,
              for (final entry in nested)
                _NestedText(
                  entry,
                  owner: owner is (String, String) ? owner.$2 : '',
                ),
            ],
          ),
      ],
    );
  }
}
