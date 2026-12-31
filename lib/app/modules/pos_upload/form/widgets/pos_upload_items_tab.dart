import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_form_parts.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_line_detail.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';

/// The lines of the POS Upload as a table, in its own order: what is on the
/// Delivery Note, in draft and in submitted Packing Slips. A tap opens a line.
class PosUploadItemsTab extends StatefulWidget {
  const PosUploadItemsTab({super.key, required this.controller});

  final PosUploadFormController controller;

  @override
  State<PosUploadItemsTab> createState() => _PosUploadItemsTabState();
}

class _PosUploadItemsTabState extends State<PosUploadItemsTab> {
  late final _searchCtrl = TextEditingController(
    text: widget.controller.searchQuery.value,
  );

  /// The opened line's row number.
  int? _open;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _clear(VoidCallback filters) {
    _searchCtrl.clear();
    filters();
  }

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      SliverToBoxAdapter(child: _search()),
      SliverToBoxAdapter(child: _chips(context)),
      Obx(() => _table(context)),
    ],
  );

  Widget _search() {
    final ctrl = widget.controller;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Obx(
        () => TextField(
          controller: _searchCtrl,
          onChanged: ctrl.filterByText,
          decoration: InputDecoration(
            labelText: 'Search Items',
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: ctrl.searchQuery.value.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Clear search',
                    onPressed: () => _clear(() => ctrl.filterByText('')),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  /// The case picked in Packing, then the lines on the Delivery Note or not.
  Widget _chips(BuildContext context) => Obx(() {
    final ctrl = widget.controller;
    final cs = Theme.of(context).colorScheme;
    // Read before the early return, so the chips appear with the note.
    final active = ctrl.noteFilter.value;
    final option = ctrl.activeCaseFilter.value;
    ctrl.packing.value;
    if (option == null && !ctrl.hasNoteSplit) return const SizedBox.shrink();
    TextStyle style(bool on) => TextStyle(
      color: on ? cs.onPrimaryContainer : cs.onSurfaceVariant,
      fontWeight: on ? FontWeight.w600 : FontWeight.normal,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (option != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InputChip(
                label: Text(option.label),
                selected: true,
                showCheckmark: false,
                selectedColor: cs.primaryContainer,
                labelStyle: style(true),
                deleteIconColor: cs.onPrimaryContainer,
                deleteButtonTooltipMessage: 'Show all cases',
                onPressed: () => ctrl.filterByCase(null),
                onDeleted: () => ctrl.filterByCase(null),
              ),
            ),
          if (ctrl.hasNoteSplit)
            for (final filter in NoteLineFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(
                    '${filter.label} ${ctrl.noteFilterCount(filter)}',
                  ),
                  selected: active == filter,
                  onSelected: (_) => ctrl.filterByNote(filter),
                  selectedColor: cs.primaryContainer,
                  checkmarkColor: cs.onPrimaryContainer,
                  labelStyle: style(active == filter),
                ),
              ),
        ],
      ),
    );
  });

  Widget _table(BuildContext context) {
    final ctrl = widget.controller;
    final scheme = context.scheme;
    final items = ctrl.filteredItems.toList();
    final upload = ctrl.posUpload.value;
    if (upload == null) return const SliverToBoxAdapter();
    if (items.isEmpty) return SliverToBoxAdapter(child: _empty(upload));

    final packing = ctrl.packing.value;
    final overview = packing ?? ctrl.lineOverview.value;
    final loadingNote = ctrl.isLoadingLinked.value;
    final loading = loadingNote || ctrl.isLoadingPackingSlips.value;
    // The lines left out of this view, one tap away.
    final hidden =
        ctrl.noteFilter.value == NoteLineFilter.onNote &&
            ctrl.hasNoteSplit &&
            ctrl.searchQuery.value.isEmpty &&
            ctrl.activeCaseFilter.value == null
        ? ctrl.noteFilterCount(NoteLineFilter.notOnNote)
        : 0;
    // Also while the note is read again, so that the columns stay in place.
    final byPacking =
        OrderProgress.usesDeliveryNote(upload.name) &&
        (overview != null || loadingNote);

    return SliverLayoutBuilder(
      builder: (context, box) {
        final columns = _Columns.of(
          context,
          box.crossAxisExtent - 32,
          byPacking: byPacking,
        );
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _TableHead(columns: columns, loading: loading),
              ),
            ),
            DecoratedSliver(
              decoration: BoxDecoration(color: scheme.fg),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Obx(() => _row(context, item, columns));
                },
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (hidden > 0)
                      _NotOnNoteRow(
                        count: hidden,
                        onTap: () =>
                            ctrl.filterByNote(NoteLineFilter.notOnNote),
                      ),
                    _ItemsEnd(
                      lines: items.length,
                      packing: packing == null || packing.hasNoSlips
                          ? null
                          : packing,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, PosUploadItem item, _Columns columns) {
    final ctrl = widget.controller;
    final packing = ctrl.packing.value;
    final overview = packing ?? ctrl.lineOverview.value;
    final line = overview?.lines[item.idx];
    final layout = ctrl.itemLayout.layout.value;
    final outline = FieldsOutline.of(ctrl.itemFields.state.value, layout);
    final slip = ctrl.activeCaseFilter.value?.psName;
    final open = _open == item.idx;
    return _LineRow(
      key: ValueKey(item.idx),
      item: item,
      columns: columns,
      line: line,
      // Not known: still loading, or the slips are not readable.
      drafts: packing == null ? '…' : (packing.slipsRead ? null : '–'),
      packed: packing == null ? '…' : null,
      open: open,
      onTap: () => setState(() => _open = open ? null : item.idx),
      title: PosUploadItemTitle(item: item, outline: outline),
      match: line == null && ctrl.resolvedSerials.isNotEmpty
          ? PosUploadMatchStatus(
              loading: ctrl.isLoadingLinked.value,
              serial: ctrl.resolvedSerials[item.idx],
            )
          : null,
      detail: !open
          ? null
          : PosUploadLineDetail(
              item: item,
              outline: outline,
              columns: layout.columns,
              serial: ctrl.resolvedSerials[item.idx],
              progress: overview == null || line == null
                  ? null
                  : LineProgressBars(
                      line: line,
                      overview: overview,
                      noteDocstatus: ctrl.deliveryNote.value?.docstatus ?? 0,
                      showPacking: packing != null,
                    ),
              slipRows: [
                for (final entry in ctrl.resolvedPsItems[item.idx] ?? const [])
                  if (slip == null || entry.psName == slip) entry,
              ],
            ),
    );
  }

  Widget _empty(PosUpload upload) {
    final ctrl = widget.controller;
    final query = ctrl.searchQuery.value;
    final option = ctrl.activeCaseFilter.value;
    if (upload.items.isEmpty) {
      return const PosUploadEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No items',
        subtitle: 'This POS Upload has no line items.',
      );
    }
    if (option != null && query.isNotEmpty) {
      return PosUploadEmptyState(
        icon: Icons.search_off,
        title: 'No results',
        subtitle: 'No items match "$query" in ${option.label}.',
        actionLabel: 'Clear filters',
        onAction: () => _clear(ctrl.clearFilters),
      );
    }
    if (option != null) {
      return PosUploadEmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No items in ${option.label}',
        subtitle: 'Try selecting a different case or remove the filter.',
        actionLabel: 'Show all',
        onAction: () => ctrl.filterByCase(null),
      );
    }
    return PosUploadEmptyState(
      icon: Icons.search_off,
      title: 'No results',
      subtitle: 'No items match "$query".',
      actionLabel: 'Clear search',
      onAction: () => _clear(() => ctrl.filterByText('')),
    );
  }
}

/// The widths of the table. On a narrow screen or with large text the figures
/// go under the name, each with its label.
class _Columns {
  const _Columns({
    required this.byPacking,
    required this.index,
    required this.figure,
    required this.stacked,
  });

  factory _Columns.of(
    BuildContext context,
    double width, {
    required bool byPacking,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final index = scaler.scale(24);
    final figure = scaler.scale(byPacking ? 48 : 64);
    final count = byPacking ? 3 : 1;
    final name = width - index - count * figure - (count + 1) * gap;
    return _Columns(
      byPacking: byPacking,
      index: index,
      figure: figure,
      stacked: name < scaler.scale(110),
    );
  }

  static const double gap = 8;

  final bool byPacking;
  final double index;
  final double figure;
  final bool stacked;

  List<String> get labels =>
      byPacking ? const ['DN', 'Draft', 'Packed'] : const ['Qty'];
}

class _TableHead extends StatelessWidget {
  const _TableHead({required this.columns, required this.loading});

  final _Columns columns;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: scheme.textMuted,
      fontWeight: FontWeight.w600,
    );
    return Container(
      decoration: BoxDecoration(
        color: scheme.fg,
        border: Border(top: BorderSide(color: scheme.border)),
      ),
      child: Column(
        children: [
          if (!columns.stacked)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: columns.index,
                    child: Text('#', style: style),
                  ),
                  const SizedBox(width: _Columns.gap),
                  Expanded(child: Text('Item', style: style)),
                  for (final label in columns.labels)
                    Padding(
                      padding: const EdgeInsets.only(left: _Columns.gap),
                      child: SizedBox(
                        width: columns.figure,
                        child: Text(
                          label,
                          style: style,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          // Always there, so that the rows do not move when loading ends.
          SizedBox(
            height: 2,
            child: loading
                ? const LinearProgressIndicator(
                    semanticsLabel: 'Loading the Delivery Note and its slips',
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    super.key,
    required this.item,
    required this.columns,
    required this.line,
    required this.drafts,
    required this.packed,
    required this.open,
    required this.onTap,
    required this.title,
    required this.match,
    required this.detail,
  });

  final PosUploadItem item;
  final _Columns columns;

  /// Null without a Delivery Note.
  final PackingLine? line;

  /// Shown in place of the figure while it is not known.
  final String? drafts;
  final String? packed;
  final bool open;
  final VoidCallback onTap;
  final Widget title;
  final Widget? match;
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = context.scheme;
    final line = this.line;
    const qty = PackingOverview.formatQty;
    final red = stageInk(context, StageColour.red);
    final blue = stageInk(context, StageColour.blue);

    Widget number(String value, {Color? colour, bool tick = false}) =>
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerEnd,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tick)
                Icon(
                  Icons.check,
                  size: 14,
                  color: colour,
                  semanticLabel: 'All packed',
                ),
              Text(
                value,
                style: text.bodyMedium?.copyWith(
                  color: colour ?? scheme.text,
                  fontWeight: colour == null ? null : FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );
    Widget none([String sign = '–']) => Text(
      sign,
      textAlign: TextAlign.end,
      style: text.bodyMedium?.copyWith(color: scheme.textMuted),
    );

    final unclear = line == null || line.unclear;
    final figures = !columns.byPacking
        ? [number(qty(item.quantity))]
        : [
            line == null
                ? none('…')
                : unclear || !line.onNote
                ? none()
                : number(qty(line.dnQty)),
            drafts != null
                ? none(drafts!)
                : unclear || line.draft == 0
                ? none()
                : number(qty(line.draft), colour: red),
            packed != null
                ? none(packed!)
                : unclear || line.packed == 0
                ? none()
                : number(
                    qty(line.packed),
                    colour: blue,
                    tick: line.status == PackingStatus.packed,
                  ),
          ];
    final problems = [
      if (line != null) ...[
        ...lineProblems(line),
        if (packed == null)
          if (overDnQtyText(line) case final over?) (text: over, serious: true),
      ],
    ];

    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: open,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: columns.index,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              '${item.idx}',
                              style: text.bodySmall?.copyWith(
                                color: scheme.textMuted,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: _Columns.gap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              title,
                              ?match,
                              for (final problem in problems)
                                Text(
                                  problem.text,
                                  style: text.bodySmall?.copyWith(
                                    color: problem.serious
                                        ? red
                                        : context.warningInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              if (columns.stacked)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 16,
                                    children: [
                                      for (final (index, figure)
                                          in figures.indexed)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${columns.labels[index]} ',
                                              style: text.bodySmall?.copyWith(
                                                color: scheme.textMuted,
                                              ),
                                            ),
                                            Flexible(child: figure),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!columns.stacked)
                          for (final (index, figure) in figures.indexed)
                            Padding(
                              padding: const EdgeInsets.only(
                                left: _Columns.gap,
                              ),
                              child: SizedBox(
                                width: columns.figure,
                                child: Semantics(
                                  label: columns.labels[index],
                                  child: figure,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (detail != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.subtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: detail,
              ),
          ],
        ),
      ),
    );
  }
}

/// The lines that are not on the Delivery Note, folded into one row.
class _NotOnNoteRow extends StatelessWidget {
  const _NotOnNoteRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      color: cs.surfaceContainerLowest,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Flexible(
                  child: StatusPill(
                    status: 'Not on the Delivery Note',
                    colorStatus: 'Disabled',
                    wrapLabel: true,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$count ${count == 1 ? 'line' : 'lines'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.scheme.textMuted,
                  ),
                ),
                const Spacer(),
                Icon(Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "End of list", with the packing totals of all lines, or how many there are.
class _ItemsEnd extends StatelessWidget {
  const _ItemsEnd({required this.packing, required this.lines});

  final int lines;

  final PackingOverview? packing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = context.scheme.textMuted;
    final packing = this.packing;
    const qty = PackingOverview.formatQty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text('End of list', style: text.labelSmall?.copyWith(color: muted)),
          const SizedBox(height: 2),
          Text(
            packing == null
                ? '$lines ${lines == 1 ? 'line' : 'lines'}'
                : [
                    'DN Qty ${qty(packing.total)}',
                    if (packing.slipsRead)
                      'Draft Packed Qty ${qty(packing.draft)}',
                    'Packed Qty ${qty(packing.packed)}',
                    if (packing.slipsRead) packing.casesCount,
                  ].join(' · '),
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
