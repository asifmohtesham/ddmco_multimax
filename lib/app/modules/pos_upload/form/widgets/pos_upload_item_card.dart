import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';

class PosUploadItemCard extends StatefulWidget {
  final PosUploadItem item;
  final FieldsState fields;
  final FieldsLayout layout;
  final int displayIndex;
  final bool isLoadingLinked;
  final bool isLoadingPS;
  final LinkedDocType linkedDocType;
  final String? resolvedSerial;

  /// How far this line is; null without a Delivery Note.
  final Widget? progress;
  final bool hasLinkedDoc;
  final List<PsItemEntry> psItems;

  const PosUploadItemCard({
    super.key,
    required this.item,
    required this.fields,
    required this.layout,
    required this.displayIndex,
    required this.isLoadingLinked,
    required this.isLoadingPS,
    required this.linkedDocType,
    required this.resolvedSerial,
    required this.progress,
    required this.hasLinkedDoc,
    required this.psItems,
  });

  @override
  State<PosUploadItemCard> createState() => _PosUploadItemCardState();
}

class _PosUploadItemCardState extends State<PosUploadItemCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(PosUploadItemCard old) {
    super.didUpdateWidget(old);
    if (old.psItems.isNotEmpty && widget.psItems.isEmpty) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final matchStatus = _resolveMatchStatus();
    String label(String key) =>
        widget.fields.label(key) ?? posUploadItemLabels[key]!;
    String value(String key) => posUploadItemFieldValue(key, widget.item);
    // A cell with a condition shows only on rows where that field has a value.
    bool applies(String key) {
      final condition = cellOf(widget.layout, key).showWhen;
      return condition == null ||
          !posUploadItemLabels.containsKey(condition) ||
          value(condition) != '—';
    }

    // The fields nested in [key]'s cell. One without its label is left out
    // on rows where it has no value.
    List<_Nested> nested(String key) => [
      for (final entry in cellOf(widget.layout, key).nested)
        if (posUploadItemLabels.containsKey(entry.key))
          if (entry.label || value(entry.key) != '—')
            (
              key: entry.key,
              label: entry.label ? label(entry.key) : null,
              value: value(entry.key),
              style: entry.style,
            ),
    ];

    final stats = [
      for (final key in orderFields(posUploadItemStatKeys, widget.layout))
        if (widget.fields.shows(key) && applies(key)) key,
    ];
    final columns = widget.layout.columns;
    final sized =
        columns != 0 ||
        stats.any((key) => cellOf(widget.layout, key).width != 0);
    Widget stat(String key) => _Stat(
      key: ValueKey(('stat', key)),
      label: label(key),
      value: value(key),
      highlight: key == 'amount',
      colorScheme: cs,
      nested: nested(key),
      horizontal: cellOf(widget.layout, key).horizontal,
    );
    final titleCell = cellOf(widget.layout, 'item_name');
    final titleNested = nested('item_name');
    final title = Text(
      widget.item.itemName,
      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
    );

    final chips = <Widget>[];

    if (widget.resolvedSerial != null && widget.resolvedSerial!.isNotEmpty) {
      chips.add(
        _InfoChip(
          icon: Icons.tag,
          label: '#${widget.resolvedSerial!}',
          backgroundColor: cs.secondaryContainer,
          foregroundColor: cs.onSecondaryContainer,
          tooltip: 'Invoice serial: ${widget.resolvedSerial!}',
        ),
      );
    }

    if (widget.isLoadingPS &&
        widget.linkedDocType == LinkedDocType.deliveryNote) {
      chips.add(
        _InfoChip(
          icon: Icons.hourglass_top_rounded,
          label: 'PS…',
          backgroundColor: Colors.blue.withValues(alpha: 0.12),
          foregroundColor: Colors.blue.shade700,
          isSpinner: true,
        ),
      );
    }

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      color: cs.surfaceContainerLowest,
      child: InkWell(
        onTap: widget.psItems.isNotEmpty
            ? () => setState(() => _expanded = !_expanded)
            : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: cs.primaryContainer,
                    child: Text(
                      '${widget.displayIndex}',
                      style: TextStyle(
                        fontSize: 9,
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: titleNested.isEmpty
                                  ? title
                                  : _NestedLayout(
                                      horizontal: titleCell.horizontal,
                                      children: [
                                        title,
                                        for (final entry in titleNested)
                                          _NestedText(
                                            entry,
                                            owner: 'item_name',
                                          ),
                                      ],
                                    ),
                            ),
                            if (widget.psItems.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              AnimatedRotation(
                                turns: _expanded ? 0.5 : 0.0,
                                duration: const Duration(milliseconds: 200),
                                child: Icon(
                                  Icons.expand_more,
                                  size: 18,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (widget.progress case final progress?) ...[
                          const SizedBox(height: 4),
                          progress,
                        ] else if (matchStatus != null) ...[
                          // A Stock Entry's lines.
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                matchStatus.icon,
                                size: 12,
                                color: matchStatus.color,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                matchStatus.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: matchStatus.color,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              // ── Stats: the POS Upload Item fields picked in Fields ──────
              if (stats.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Divider(height: 1),
                const SizedBox(height: 8),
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
                            cellOf(widget.layout, key).fraction ??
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
              ],

              // ── Chips ────────────────────────────────────────────────────
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: chips),
              ],

              // ── Expanded PS items panel ─────────────────────────────────
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child: _expanded
                    ? _buildPsItemsPanel(context)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPsItemsPanel(BuildContext context) {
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
          for (int i = 0; i < widget.psItems.length; i++) ...[
            if (i > 0) const Divider(height: 16, thickness: 0.5),
            _buildPsItemRow(context, widget.psItems[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildPsItemRow(BuildContext context, PsItemEntry entry) {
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

  _MatchStatus? _resolveMatchStatus() {
    if (!widget.hasLinkedDoc) return null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (widget.isLoadingLinked) {
      return _MatchStatus(
        icon: Icons.hourglass_top,
        label: 'Checking…',
        color: isDark ? AppColors.orange300 : AppColors.orange700,
      );
    }
    if (widget.resolvedSerial != null && widget.resolvedSerial!.isNotEmpty) {
      return _MatchStatus(
        icon: Icons.check_circle,
        label: 'Matched',
        color: isDark ? AppColors.green300 : AppColors.green700,
      );
    }
    if (widget.resolvedSerial != null) {
      return _MatchStatus(
        icon: Icons.check_circle_outline,
        label: 'Matched – no serial',
        color: isDark ? AppColors.cyan300 : AppColors.cyan700,
      );
    }
    return _MatchStatus(
      icon: Icons.cancel_outlined,
      label: 'Not found',
      color: isDark ? AppColors.red300 : AppColors.red700,
    );
  }
}

class _MatchStatus {
  final IconData icon;
  final String label;
  final Color color;
  const _MatchStatus({
    required this.icon,
    required this.label,
    required this.color,
  });
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final String? tooltip;
  final bool isSpinner;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.tooltip,
    this.isSpinner = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget iconWidget = isSpinner
        ? SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: foregroundColor,
            ),
          )
        : Icon(icon, size: 13, color: foregroundColor);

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
  final ColorScheme? colorScheme;
  final List<_Nested> nested;
  final bool horizontal;
  const _Stat({
    super.key,
    required this.label,
    required this.value,
    this.highlight = false,
    this.colorScheme,
    this.nested = const [],
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme ?? Theme.of(context).colorScheme;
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
