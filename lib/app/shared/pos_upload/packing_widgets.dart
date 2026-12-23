import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';

/// Text colour of a packing status, readable on a card in both themes.
///
/// As Frappe colours the documents behind the figures: a draft Packing Slip
/// red, a submitted one blue. Over DN Qty is red too, and always says so.
Color packingInk(BuildContext context, PackingStatus status) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (status) {
    PackingStatus.notPacked => context.scheme.textMuted,
    PackingStatus.packing => dark ? AppColors.red300 : AppColors.red700,
    PackingStatus.partPacked =>
      dark ? AppColors.orange300 : AppColors.orange700,
    PackingStatus.packed => dark ? AppColors.blue300 : AppColors.blue700,
    PackingStatus.over => dark ? AppColors.red300 : AppColors.red700,
  };
}

/// Colour of a quantity in draft slips; muted when there is none.
Color draftQtyInk(BuildContext context, double qty) => packingInk(
  context,
  qty == 0 ? PackingStatus.notPacked : PackingStatus.packing,
);

/// Colour of a quantity in submitted slips; muted when there is none.
Color packedQtyInk(BuildContext context, double qty) => packingInk(
  context,
  qty == 0 ? PackingStatus.notPacked : PackingStatus.packed,
);

/// A [StatusPill] status that has the colour of [status].
String _pillColour(PackingStatus status) => switch (status) {
  PackingStatus.notPacked => 'Disabled',
  PackingStatus.packing || PackingStatus.over => 'Draft',
  PackingStatus.partPacked => 'Pending',
  PackingStatus.packed => 'Submitted',
};

/// The pill of a packing status: "Packing in Draft" in red, and so on.
class PackingStatusPill extends StatelessWidget {
  const PackingStatusPill(this.status, {super.key});

  final PackingStatus status;

  @override
  Widget build(BuildContext context) => StatusPill(
    status: status.label,
    colorStatus: _pillColour(status),
    wrapLabel: true,
  );
}

/// Submitted slips blue, draft slips red, the rest of [total] grey.
class _PackingBar extends StatelessWidget {
  const _PackingBar({
    required this.packed,
    required this.draft,
    required this.total,
  });

  final double packed;
  final double draft;
  final double total;

  @override
  Widget build(BuildContext context) {
    int part(double qty) =>
        total <= 0 ? 0 : (qty / total * 1000).round().clamp(0, 1000);
    final blue = part(packed);
    final red = part(draft).clamp(0, 1000 - blue);
    final rest = 1000 - blue - red;
    // The text beside it says the same.
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          height: 6,
          child: Row(
            // Without it the empty boxes have no height.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (blue > 0)
                Expanded(
                  flex: blue,
                  child: const ColoredBox(color: AppColors.blue500),
                ),
              if (red > 0)
                Expanded(
                  flex: red,
                  child: const ColoredBox(color: AppColors.red500),
                ),
              if (rest > 0)
                Expanded(
                  flex: rest,
                  child: ColoredBox(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Packing card: status pill, a bar in three parts and what it counts,
/// with what the reader has to know about the figures. Used by the POS Upload
/// and the Delivery Note form.
class PackingSummaryBanner extends StatelessWidget {
  const PackingSummaryBanner({
    super.key,
    required this.packing,
    this.failed = false,
  });

  /// Null while the slips are loading.
  final PackingOverview? packing;

  /// The slips could not be read, for another reason than permissions.
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final packing = this.packing;
    final theme = Theme.of(context);
    final muted = context.scheme.textMuted;
    final small = theme.textTheme.bodySmall?.copyWith(color: muted);
    const qty = PackingOverview.formatQty;
    final notes = [
      if (failed) 'Packing Slips could not be read. Pull down to try again.',
      ...?packing?.notes,
    ];

    Widget figure(String number, String words, Color ink) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: number,
            style: TextStyle(color: ink, fontWeight: FontWeight.w600),
          ),
          TextSpan(text: ' $words'),
        ],
      ),
      style: small,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Packing',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (packing == null)
                SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: muted,
                  ),
                )
              else if (!packing.hasNoSlips)
                Flexible(child: PackingStatusPill(packing.status)),
            ],
          ),
          const SizedBox(height: 6),
          if (packing == null)
            Text('Loading Packing Slips…', style: small)
          else if (packing.hasNoSlips)
            Text('No Packing Slips', style: small)
          else ...[
            _PackingBar(
              packed: packing.packed,
              draft: packing.draft,
              total: packing.total,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                figure(
                  qty(packing.packed),
                  'Packed',
                  packedQtyInk(context, packing.packed),
                ),
                if (packing.slipsRead)
                  figure(
                    qty(packing.draft),
                    'in Draft Packing Slips',
                    draftQtyInk(context, packing.draft),
                  ),
                figure(qty(packing.notStarted), 'Not Started', muted),
                Text(
                  'of ${qty(packing.total)} on the Delivery Note'
                  '${packing.slipsRead ? ' · ${packing.casesCount}' : ''}',
                  style: small,
                ),
              ],
            ),
          ],
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(note, style: small),
            ),
        ],
      ),
    );
  }
}

/// How far a line is packed: DN Qty, Draft Packed Qty and Packed Qty, the bar,
/// and a pill for each Packing Slip holding the line ("Case 1 · 80", red while
/// the slip is a draft, blue once submitted).
class PackingLineProgress extends StatelessWidget {
  const PackingLineProgress({
    super.key,
    required this.line,
    required this.unit,
  });

  final PackingLine line;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.scheme.textMuted;
    final label = theme.textTheme.labelSmall?.copyWith(color: muted);
    if (line.unclear) return Text('Packed Qty: Check UOM', style: label);

    const qty = PackingOverview.formatQty;
    Widget figure(String name, String value, Color ink) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(name, style: label),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            figure(
              'DN Qty',
              '${qty(line.dnQty)} $unit',
              theme.colorScheme.onSurface,
            ),
            figure(
              'Draft Packed Qty',
              qty(line.draft),
              draftQtyInk(context, line.draft),
            ),
            figure(
              'Packed Qty',
              qty(line.packed),
              packedQtyInk(context, line.packed),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _PackingBar(packed: line.packed, draft: line.draft, total: line.dnQty),
        if (line.status == PackingStatus.over)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Over DN Qty',
              style: label?.copyWith(
                color: packingInk(context, PackingStatus.over),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (line.slips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final slip in line.slips)
                  Semantics(
                    label:
                        '${slip.label}, '
                        '${slip.draft ? 'Draft' : 'Submitted'} Packing Slip',
                    excludeSemantics: true,
                    child: StatusPill(
                      status: slip.label,
                      colorStatus: slip.draft ? 'Draft' : 'Submitted',
                      wrapLabel: true,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
