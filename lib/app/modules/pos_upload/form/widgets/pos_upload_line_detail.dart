import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';

/// Whether [field] shows on [item]: it is picked, its condition is met, and
/// without a label it is not just a dash.
bool _applies(PlacedField field, PosUploadItem item) {
  String value(String key) => posUploadItemFieldValue(key, item);
  final condition = field.showWhen;
  if (!field.shown ||
      condition != null &&
          posUploadItemLabels.containsKey(condition) &&
          value(condition) == '—') {
    return false;
  }
  return field.label ||
      value(field.key) != '—' ||
      field.kids.any((kid) => _applies(kid, item));
}

/// The name of a line with the fields nested in it (Ref Code by default).
class PosUploadItemTitle extends StatelessWidget {
  const PosUploadItemTitle({
    super.key,
    required this.item,
    required this.outline,
  });

  final PosUploadItem item;
  final FieldsOutline outline;

  @override
  Widget build(BuildContext context) =>
      _Cell(field: outline.find('item_name')!, item: item);
}

/// The example over the Fields list.
Widget posUploadFieldsPreview(
  BuildContext context,
  FieldsOutline outline,
  int columns,
) => Padding(
  padding: const EdgeInsets.all(12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PosUploadItemTitle(item: posUploadItemExample, outline: outline),
      const SizedBox(height: 8),
      PosUploadLineDetail(
        item: posUploadItemExample,
        outline: outline,
        columns: columns,
        serial: null,
        progress: null,
        slipRows: const [],
      ),
    ],
  ),
);

/// An opened line: how far it is, the fields picked in Fields, its invoice
/// serial and its Packing Slip rows.
class PosUploadLineDetail extends StatelessWidget {
  const PosUploadLineDetail({
    super.key,
    required this.item,
    required this.outline,
    required this.columns,
    required this.serial,
    required this.progress,
    required this.slipRows,
  });

  final PosUploadItem item;
  final FieldsOutline outline;

  /// Fields on a line; 0 for as many as fit.
  final int columns;
  final String? serial;

  /// Null without a Delivery Note.
  final Widget? progress;
  final List<PsItemEntry> slipRows;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final stats = [
      for (final field in outline.fields)
        if (field.key != 'item_name' && _applies(field, item)) field,
    ];
    final sized = columns != 0 || stats.any((field) => field.width != 0);
    Widget stat(PlacedField field) =>
        _Cell(key: ValueKey(('stat', field.key)), field: field, item: item);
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
                children: [for (final field in stats) stat(field)],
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
                double? width(PlacedField field) {
                  final share =
                      field.fraction ?? (columns == 0 ? null : 1 / columns);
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
                      for (final field in stats)
                        if (width(field) case final cellWidth?)
                          SizedBox(width: cellWidth, child: stat(field))
                        else
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: line),
                            child: stat(field),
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

/// A field with its label over it and the fields nested in it: under the
/// value, or beside it (wrapping when the line is too short).
class _Cell extends StatelessWidget {
  const _Cell({super.key, required this.field, required this.item});

  final PlacedField field;
  final PosUploadItem item;

  static TextStyle? _style(BuildContext context, PlacedField field) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return switch (field.style) {
      NestedStyle.secondary => theme.textTheme.bodySmall?.copyWith(
        color: cs.onSurfaceVariant,
      ),
      final style => theme.textTheme.bodyMedium?.copyWith(
        fontWeight: style == NestedStyle.bold ? FontWeight.w600 : null,
        color: field.key == 'amount' ? cs.tertiary : null,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String value(PlacedField field) => field.key == 'item_name'
        ? item.itemName
        : posUploadItemFieldValue(field.key, item);
    final own = Text(value(field), style: _style(context, field));
    final kids = [
      for (final kid in field.kids)
        if (_applies(kid, item))
          KeyedSubtree(
            key: ValueKey(('nested', field.key, kid.key)),
            child: kid.label
                ? Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${kid.name}: ', style: labelStyle),
                        TextSpan(text: value(kid)),
                      ],
                    ),
                    style: _style(context, kid),
                  )
                : Text(value(kid), style: _style(context, kid)),
          ),
    ];
    if (!field.label && kids.isEmpty) return own;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (field.label) Text(field.name, style: labelStyle),
        if (field.beside && kids.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [own, ...kids],
          )
        else ...[
          own,
          ...kids,
        ],
      ],
    );
  }
}
