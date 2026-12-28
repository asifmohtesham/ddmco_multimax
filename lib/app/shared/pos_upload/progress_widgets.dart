import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';

Color _fill(StageColour colour) => switch (colour) {
  StageColour.grey => AppColors.gray500,
  StageColour.red => AppColors.red500,
  StageColour.blue => AppColors.blue500,
  StageColour.orange => AppColors.orange500,
  StageColour.green => AppColors.green500,
};

/// Text colour of a stage, readable on a card in both themes.
Color stageInk(BuildContext context, StageColour colour) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (colour) {
    StageColour.grey => context.scheme.textMuted,
    StageColour.red => dark ? AppColors.red300 : AppColors.red700,
    StageColour.blue => dark ? AppColors.blue300 : AppColors.blue700,
    StageColour.orange => dark ? AppColors.orange300 : AppColors.orange700,
    StageColour.green => dark ? AppColors.green300 : AppColors.green700,
  };
}

/// A bar filled from the left. The text beside it says the same.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.fills});

  final List<StageFill> fills;

  @override
  Widget build(BuildContext context) {
    final rest = 100 - fills.fold<int>(0, (sum, fill) => sum + fill.percent);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          height: 6,
          child: Row(
            // Without it the empty boxes have no height.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final fill in fills)
                if (fill.percent > 0)
                  Expanded(
                    flex: fill.percent,
                    child: ColoredBox(color: _fill(fill.colour)),
                  ),
              if (rest > 0)
                Expanded(
                  flex: rest,
                  child: ColoredBox(
                    // Neutral: the theme's own tint reads as a pale red.
                    color: context.scheme.border,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How far the whole order is: a bar with one part per stage, a row for every
/// stage that has something to say, and what comes next. The narrow layout of
/// the Desk forms. Used by the POS Upload and the Delivery Note form.
class OrderProgressCard extends StatelessWidget {
  const OrderProgressCard({super.key, required this.progress});

  final OrderProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.scheme.textMuted;
    final small = theme.textTheme.bodySmall?.copyWith(color: muted);
    final step = progress.step;

    Widget row(OrderStage stage) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(
                '${stage.done && !progress.cancelled ? '✓ ' : ''}${stage.name}',
                style: small?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: stage.current ? FontWeight.w700 : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Text.rich(
                TextSpan(
                  children: [
                    if (stage.state.isNotEmpty)
                      TextSpan(
                        text: stage.state,
                        style: TextStyle(
                          color: stageInk(context, stage.colour),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (stage.details.isNotEmpty)
                      TextSpan(
                        text:
                            '${stage.state.isEmpty ? '' : '\n'}'
                            '${stage.details.join(' · ')}',
                      ),
                  ],
                ),
                style: small,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
      ),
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
                  'Order Progress',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (step > 0)
                Text('Step $step of ${progress.stages.length}', style: small),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (index, stage) in progress.stages.indexed) ...[
                if (index > 0) const SizedBox(width: 3),
                Expanded(child: ProgressBar(fills: stage.fills)),
              ],
            ],
          ),
          const SizedBox(height: 2),
          for (final stage in progress.stages)
            if (stage.hasSomethingToSay) row(stage),
          if (progress.next.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Next: ${progress.next}', style: small),
            ),
          if (progress.warning.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: context.warningInk,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      progress.warning,
                      style: small?.copyWith(
                        color: context.warningInk,
                        fontWeight: FontWeight.w600,
                      ),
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

/// How far one POS Upload line is: a bar for what is in the Delivery Note, red
/// while the note is a draft and blue once submitted, and one for what is in
/// Packing Slips, by the state of the slips. Only problems and cases are pills.
class LineProgressBars extends StatelessWidget {
  const LineProgressBars({
    super.key,
    required this.line,
    required this.overview,
    required this.noteDocstatus,
    this.showPacking = true,
    this.onSlipsTap,
  });

  final PackingLine line;

  /// The note [line] is on.
  final PackingOverview overview;
  final int noteDocstatus;

  /// False while the slips are loading.
  final bool showPacking;

  /// Opens the Packing Slips.
  final VoidCallback? onSlipsTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.scheme.textMuted;
    final small = theme.textTheme.bodySmall?.copyWith(color: muted);
    const qty = PackingOverview.formatQty;

    String caption(double part, double whole, String where) =>
        '${qty(part)} of ${qty(whole)} in $where · ${stagePercent(part, whole)}%';
    // [colour] is a status that has the colour wanted.
    Widget pill(String text, String colour) =>
        StatusPill(status: text, colorStatus: colour, wrapLabel: true);
    Widget part(
      String text,
      List<StageFill>? fills,
      List<Widget> pills, {
      bool opens = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(text, style: small)),
            if (opens) Icon(Icons.chevron_right, size: 16, color: muted),
          ],
        ),
        if (fills != null) ...[
          const SizedBox(height: 3),
          ProgressBar(fills: fills),
        ],
        if (pills.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 6, runSpacing: 4, children: pills),
          ),
      ],
    );

    // As exact as the comparison, so that a pill never says "Short by 0".
    final exact = NumberFormat('#,##0.###').format;
    final difference = exact(line.difference.abs());
    final problem = switch (line.problem) {
      null => null,
      LineProblem.missing => pill('Missing', 'Draft'),
      LineProblem.checkUom => pill('Check UOM', 'Draft'),
      LineProblem.over => pill('Over by $difference', 'Draft'),
      LineProblem.short => pill('Short by $difference', 'Pending'),
      LineProblem.checkBuckles => pill('Check Buckles', 'Pending'),
    };
    // A line that is short can lack buckles too.
    final bucklesToo =
        line.checkBuckles &&
        line.problem != LineProblem.checkBuckles &&
        line.problem != LineProblem.missing;
    final inNote = part(
      line.unclear
          ? 'The UOMs do not compare'
          : caption(line.picked, line.ordered, 'Delivery Note'),
      line.unclear
          ? null
          : [
              (
                colour: switch (noteDocstatus) {
                  0 => StageColour.red,
                  1 => StageColour.blue,
                  _ => StageColour.grey,
                },
                percent: stagePercent(line.picked, line.ordered),
              ),
            ],
      [
        ?problem,
        if (bucklesToo) pill('Check Buckles', 'Pending'),
        if (line.halfCounted)
          Text('Straps without buckles count half.', style: small),
      ],
    );

    // Nothing to pack, or a submitted note that was never packed.
    if (!showPacking ||
        line.whole <= 0 ||
        (overview.hasNoSlips && noteDocstatus != 0)) {
      return inNote;
    }

    final packed = line.packedOfWhole;
    final draft = line.draftOfWhole;
    final onSlips = ((packed + draft) * 1000).round() / 1000;
    final blue = stagePercent(packed, line.whole);
    final both = stagePercent(onSlips, line.whole);
    final slips = line.slips;
    final opens = onSlipsTap != null && slips.isNotEmpty;
    Widget inSlips = part(
      line.unclear
          ? 'Packing Slips'
          : caption(
              onSlips,
              line.whole,
              overview.slipsRead ? 'Packing Slips' : 'submitted Packing Slips',
            ),
      line.unclear
          ? null
          : [
              if (blue > 0) (colour: StageColour.blue, percent: blue),
              if (draft > 0)
                (
                  colour: StageColour.red,
                  percent: both > blue ? both - blue : (blue < 100 ? 1 : 0),
                ),
            ],
      [
        for (final slip in slips)
          Semantics(
            label:
                '${_caseLabel(slip, slips.length)}, '
                '${slip.draft ? 'Draft' : 'Submitted'} Packing Slip',
            excludeSemantics: true,
            child: pill(
              '${slip.draft ? '' : '✓ '}${_caseLabel(slip, slips.length)}',
              slip.draft ? 'Draft' : 'Submitted',
            ),
          ),
        if (!line.unclear && line.overDnQty > 0)
          pill('${exact(line.overDnQty)} over DN Qty', 'Draft'),
      ],
      opens: opens,
    );
    if (opens) {
      inSlips = Tooltip(
        message: 'Open the Packing Slips',
        child: InkWell(
          onTap: onSlipsTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: inSlips,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [inNote, const SizedBox(height: 8), inSlips],
    );
  }

  /// "Case #2", or "Case #2 · 80" when the line is on several slips: with one,
  /// its quantity is the line's and already said.
  String _caseLabel(PackingLineSlip slip, int count) {
    final where = switch (slip.cases.length) {
      0 => 'No Case',
      1 => 'Case #${slip.cases.single}',
      _ => 'Cases #${PackingOverview.ranges(slip.cases)}',
    };
    return count > 1 && !line.unclear
        ? '$where · ${PackingOverview.formatQty(slip.qty)}'
        : where;
  }
}
