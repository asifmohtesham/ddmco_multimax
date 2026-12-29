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

/// One bar with a part per stage of the order.
class OrderTrack extends StatelessWidget {
  const OrderTrack({super.key, required this.progress});

  final OrderProgress progress;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (index, stage) in progress.stages.indexed) ...[
        if (index > 0) const SizedBox(width: 3),
        Expanded(child: ProgressBar(fills: stage.fills)),
      ],
    ],
  );
}

/// The stages of the order below each other, for a narrow screen: a mark on a
/// line, the stage and its state or time. A document that is under way also has
/// its bar and its figures. [OrderTrack] is the same on a wide one.
class OrderSteps extends StatelessWidget {
  const OrderSteps({super.key, required this.progress});

  final OrderProgress progress;

  static const double _mark = 18;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, stage) in progress.stages.indexed)
        _step(context, stage, last: index == progress.stages.length - 1),
    ],
  );

  Widget _step(BuildContext context, OrderStage stage, {required bool last}) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    final small = theme.textTheme.bodySmall?.copyWith(color: scheme.textMuted);
    // Nothing follows the last stage: there the order is finished.
    final done = stage.done || (last && stage.current);
    final underWay = !done && (stage.current || stage.reached);
    final details = stage.details.join(' · ');
    // Without a state it is a time, or a word such as "Picked up".
    final brief = stage.state.isEmpty ? details : stage.state;
    final figures = underWay && stage.state.isNotEmpty;
    final line =
        MediaQuery.textScalerOf(context).scale(small?.fontSize ?? 12) *
        (small?.height ?? 1.4);
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _mark,
              child: Column(
                children: [
                  // Level with the first line of the text.
                  SizedBox(height: ((line - _mark) / 2).clamp(0, _mark)),
                  _markOf(context, stage, done: done, underWay: underWay),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        color: stage.done ? _fill(stage.colour) : scheme.border,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                            stage.name,
                            style: small?.copyWith(
                              color: done || underWay
                                  ? scheme.text
                                  : scheme.textMuted,
                              fontWeight: stage.current
                                  ? FontWeight.w700
                                  : null,
                            ),
                          ),
                          if (brief.isNotEmpty)
                            Text(
                              brief,
                              style: stage.state.isEmpty
                                  ? small
                                  : small?.copyWith(
                                      color: stageInk(context, stage.colour),
                                      fontWeight: FontWeight.w600,
                                    ),
                            ),
                        ],
                      ),
                    ),
                    if (figures && stage.fills.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      ProgressBar(fills: stage.fills),
                    ],
                    if (figures && details.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(details, style: small),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _markOf(
    BuildContext context,
    OrderStage stage, {
    required bool done,
    required bool underWay,
  }) {
    final colour = done || underWay
        ? _fill(stage.colour)
        : context.scheme.textSubtle;
    return Semantics(
      label: stage.skipped
          ? 'Skipped'
          : done
          ? 'Done'
          : underWay
          ? 'Under way'
          : 'Not started',
      child: Container(
        width: _mark,
        height: _mark,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done && !stage.skipped ? colour : null,
          border: Border.all(color: colour, width: underWay ? 5 : 2),
        ),
        child: stage.skipped
            ? Icon(Icons.remove, size: 12, color: context.scheme.textMuted)
            : done
            ? const Icon(Icons.check, size: 12, color: Colors.white)
            : null,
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
          OrderTrack(progress: progress),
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

/// As exact as the comparison, so that nothing says "Short by 0".
final _exact = NumberFormat('#,##0.###');

/// What is wrong with [line] on its Delivery Note; a serious problem is red,
/// another one orange.
List<({String text, bool serious})> lineProblems(PackingLine line) {
  final difference = _exact.format(line.difference.abs());
  return [
    ?switch (line.problem) {
      null => null,
      LineProblem.missing => (text: 'Missing', serious: true),
      LineProblem.checkUom => (text: 'Check UOM', serious: true),
      LineProblem.over => (text: 'Over by $difference', serious: true),
      LineProblem.short => (text: 'Short by $difference', serious: false),
      LineProblem.checkBuckles => (text: 'Check Buckles', serious: false),
    },
    // A line that is short can lack buckles too.
    if (line.checkBuckles &&
        line.problem != LineProblem.checkBuckles &&
        line.problem != LineProblem.missing)
      (text: 'Check Buckles', serious: false),
  ];
}

/// "12 over DN Qty", or null when no more is in slips than on the note.
String? overDnQtyText(PackingLine line) => line.unclear || line.overDnQty <= 0
    ? null
    : '${_exact.format(line.overDnQty)} over DN Qty';

/// What stands above a line's bar: the document on the left, how much of the line
/// is in it on the right. Two lines when the text is large.
class BarCaption extends StatelessWidget {
  const BarCaption({
    super.key,
    required this.name,
    this.figures = '',
    this.opens = false,
  });

  final String name;
  final String figures;

  /// Whether a tap opens the document.
  final bool opens;

  @override
  Widget build(BuildContext context) {
    final muted = context.scheme.textMuted;
    final small = Theme.of(context).textTheme.bodySmall;
    return MergeSemantics(
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    name,
                    style: small?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                if (opens) Icon(Icons.chevron_right, size: 16, color: muted),
              ],
            ),
            if (figures.isNotEmpty)
              Text(figures, style: small?.copyWith(color: muted)),
          ],
        ),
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

    String figures(double part, double whole) =>
        '${qty(part)} of ${qty(whole)} · ${stagePercent(part, whole)}%';
    // [colour] is a status that has the colour wanted.
    Widget pill(String text, String colour) =>
        StatusPill(status: text, colorStatus: colour, wrapLabel: true);
    Widget part(
      BarCaption caption,
      List<StageFill>? fills,
      List<Widget> pills,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        caption,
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

    final inNote = part(
      BarCaption(
        name: 'Delivery Note',
        figures: line.unclear
            ? 'The UOMs do not compare'
            : figures(line.picked, line.ordered),
      ),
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
        for (final problem in lineProblems(line))
          pill(problem.text, problem.serious ? 'Draft' : 'Pending'),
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
      BarCaption(
        name: overview.slipsRead ? 'Packing Slips' : 'Submitted Packing Slips',
        figures: line.unclear ? '' : figures(onSlips, line.whole),
        opens: opens,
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
        if (overDnQtyText(line) case final over?) pill(over, 'Draft'),
      ],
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
