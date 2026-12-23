import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_overview.dart';

/// Text colour of a packing status, readable on a card in both themes.
Color packingInk(BuildContext context, PackingStatus status) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (status) {
    PackingStatus.notPacked => context.scheme.textMuted,
    PackingStatus.packing => dark ? AppColors.blue300 : AppColors.blue700,
    PackingStatus.partPacked => dark ? AppColors.orange300 : AppColors.orange700,
    PackingStatus.packed => dark ? AppColors.green300 : AppColors.green700,
    PackingStatus.over => dark ? AppColors.red300 : AppColors.red700,
  };
}

Color _packingBase(PackingStatus status) => switch (status) {
  PackingStatus.notPacked => AppColors.gray500,
  PackingStatus.packing => AppColors.blue500,
  PackingStatus.partPacked => AppColors.orange500,
  PackingStatus.packed => AppColors.green500,
  PackingStatus.over => AppColors.red500,
};

/// "Packed 480 of 1,560 · 3 cases", with what the reader has to know about the
/// figures below it. Used by the POS Upload and the Delivery Note form.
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
    final status = packing?.status ?? PackingStatus.packing;
    final ink = packingInk(context, status);
    final base = _packingBase(status);
    final text = Theme.of(context).textTheme.bodySmall;
    final notes = [
      if (failed) 'Packing Slips could not be read. Pull down to try again.',
      ...?packing?.notes,
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: base.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: base.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (packing == null)
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: ink),
            )
          else
            Icon(Icons.inventory_outlined, size: 16, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  packing?.summary ?? 'Loading Packing Slips…',
                  style: text?.copyWith(color: ink, fontWeight: FontWeight.w600),
                ),
                for (final note in notes)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      note,
                      style: text?.copyWith(color: context.scheme.textMuted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How far a line is packed: a bar (submitted slips green, draft slips blue)
/// and "0 packed · 120 in draft of 240 Nos".
class PackingLineProgress extends StatelessWidget {
  const PackingLineProgress({super.key, required this.line, required this.unit});

  final PackingLine line;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: packingInk(context, line.status));
    if (line.unclear) return Text('Packed: check UOM', style: style);

    double share(double qty) =>
        line.dnQty <= 0 ? 0 : (qty / line.dnQty).clamp(0.0, 1.0);
    Widget bar(double value, Color color, Color track) =>
        LinearProgressIndicator(
          value: value,
          color: color,
          backgroundColor: track,
          borderRadius: BorderRadius.circular(2),
        );
    const qty = PackingOverview.formatQty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The text below says the same.
        ExcludeSemantics(
          child: Stack(
            children: [
              bar(
                share(line.packed + line.draft),
                AppColors.blue500,
                Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
              bar(share(line.packed), AppColors.green500, Colors.transparent),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${qty(line.packed)} packed'
          '${line.draft == 0 ? '' : ' · ${qty(line.draft)} in draft'}'
          ' of ${qty(line.dnQty)} $unit'
          '${line.status == PackingStatus.over ? ' · over DN Qty' : ''}',
          style: style,
        ),
      ],
    );
  }
}
