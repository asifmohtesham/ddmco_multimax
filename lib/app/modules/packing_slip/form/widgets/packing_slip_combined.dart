import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/modules/global_widgets/item_image.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dn_link_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_nested.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_other_slips_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';

/// What the open case holds, then the whole Delivery Note by invoice serial.
class PackingSlipCombined extends StatefulWidget {
  const PackingSlipCombined({super.key});

  @override
  State<PackingSlipCombined> createState() => _PackingSlipCombinedState();
}

class _PackingSlipCombinedState extends State<PackingSlipCombined> {
  final controller = Get.find<PackingSlipFormController>();
  final _revealed = GlobalKey();
  String? _toReveal;
  late final Worker _packedWorker;

  @override
  void initState() {
    super.initState();
    _packedWorker = ever(controller.recentlyPackedDnDetail, (dnDetail) {
      // After a tap the user is in the list below and stays there.
      if (dnDetail.isEmpty || !controller.packedByScan) return;
      _toReveal = dnDetail;
      // The row comes with the frame after this one.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => WidgetsBinding.instance.addPostFrameCallback((_) => _reveal()),
      );
    });
  }

  @override
  void dispose() {
    _packedWorker.dispose();
    super.dispose();
  }

  void _reveal() {
    final row = _revealed.currentContext;
    if (!mounted || row == null) return;
    for (final edge in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      Scrollable.ensureVisible(row, alignmentPolicy: edge);
    }
  }

  String _headingName(String serial, List<PackingSlipItem> rows) =>
      controller.nameOfSerial(serial, orElse: rows.first.itemName);

  /// The Item Group of all [rows]; empty when they differ, as a strap and its
  /// buckle do.
  String _sharedGroup(List<PackingSlipItem> rows) {
    final all = {for (final row in rows) controller.itemGroupOf(row)};
    return all.length == 1 ? all.single : '';
  }

  Widget _caseHeading(
    String serial,
    List<PackingSlipItem> rows, {
    required bool labelled,
  }) => Container(
    color: context.scheme.subtle,
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpace.s4,
      vertical: AppSpace.s2,
    ),
    child: PackingSerialHeading(
      serial: serial,
      name: _headingName(serial, rows),
      itemGroup: _sharedGroup(rows),
      labelled: labelled,
    ),
  );

  @override
  Widget build(BuildContext context) => Obx(() {
    final items = controller.packingSlip.value!.items;
    // The last one packed stays in sight however full the case is.
    final groups = controller.caseBySerial.entries;
    final labelled = controller.fieldLabels.value;
    final toReveal = items.firstWhereOrNull((it) => it.dnDetail == _toReveal);
    final hasNote = controller.linkedDeliveryNote.value != null;
    final listed = controller.rowsIn(controller.shownFilter).entries.toList();

    return SliverMainAxisGroup(
      slivers: [
        // Built whole, so that a row anywhere in it can be scrolled to.
        _SteadySliver(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PackingSlipOtherSlipsBanner(),
              const PackingSlipDnLinkBanner(),
              if (items.isEmpty)
                _EmptyCase(
                  label: controller.openCaseLabel,
                  canPack: controller.isDraft && controller.leftOnNote > 0,
                  canTap: controller.shownFilter != 'Completed',
                )
              else
                Material(
                  color: context.scheme.fg,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s4,
                      vertical: AppSpace.s3,
                    ),
                    child: _SectionHeading(
                      controller.openCaseLabel,
                      [
                        packQty(controller.packingSlip.value!.totalQty),
                        if (items.length == 1 && items.single.uom.isNotEmpty)
                          items.single.uom,
                      ].join(' '),
                      valueLabel: 'Total Qty',
                    ),
                  ),
                ),
              for (final MapEntry(key: serial, value: rows) in groups)
                for (final (index, item) in rows.indexed)
                  Column(
                    // The first row comes into sight with its heading.
                    key: identical(item, toReveal) ? _revealed : null,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(height: 1),
                      if (index == 0) ...[
                        _caseHeading(serial, rows, labelled: labelled),
                        const Divider(height: 1),
                      ],
                      _CaseRow(
                        item,
                        // One item alone has the quantity in the heading.
                        showQty: items.length > 1,
                        labelled: labelled,
                        heading: _headingName(serial, rows),
                        showGroup: _sharedGroup(rows).isEmpty,
                      ),
                    ],
                  ),
            ],
          ),
        ),
        if (hasNote) ...[
          const SliverToBoxAdapter(child: _NoteProgress()),
          const SliverToBoxAdapter(child: _Filters()),
          if (listed.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(AppSpace.s6),
                child: Text(
                  'No items to display.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: listed.length,
              itemBuilder: (_, index) => PackingSerialSection(
                key: ValueKey(listed[index].key),
                serial: listed[index].key,
                rows: listed[index].value,
              ),
            ),
        ],
      ],
    );
  });
}

/// Holds the list below still while [child] grows or shrinks out of sight
/// above it: a row packed with a tap is added at its top.
class _SteadySliver extends SingleChildRenderObjectWidget {
  const _SteadySliver({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSteadySliver();
}

class _RenderSteadySliver extends RenderSliverToBoxAdapter {
  double? _extent;

  @override
  void performLayout() {
    super.performLayout();
    final before = _extent;
    final now = _extent = geometry!.scrollExtent;
    // The strip of cases covers the overlap.
    final hidden = constraints.scrollOffset + constraints.overlap;
    if (before == null || now == before) return;
    final grown = now - before;
    // It grows at its top; a row that goes may be one in sight.
    if (hidden >= (grown > 0 ? grown : before)) {
      geometry = SliverGeometry(scrollOffsetCorrection: grown);
    }
  }
}

/// Names what the rows under it add up to: '[title]   [value]'.
class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title, this.value, {this.valueLabel});

  final String title;
  final String value;
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    // Larger than any quantity in the rows it adds up.
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(
      color: context.scheme.text,
      fontWeight: FontWeight.w700,
    );
    return MergeSemantics(
      child: Semantics(
        header: true,
        // Large text takes a second line.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpace.s3,
          children: [
            Text(title, style: style),
            Wrap(
              spacing: AppSpace.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (valueLabel case final label?)
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.scheme.textMuted,
                    ),
                  ),
                Text(value, style: style),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The whole note: what is left of it, and how much is packed.
class _NoteProgress extends GetView<PackingSlipFormController> {
  const _NoteProgress();

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final all = controller.noteQty;
    final left = controller.leftOnNote;
    final packed = controller.packedOnNote;
    final cases = controller.filledCases ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s4,
        AppSpace.s5,
        AppSpace.s4,
        AppSpace.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeading(
            'Delivery Note',
            left <= 0 ? 'Nothing left' : '${packQty(left)} left',
          ),
          const SizedBox(height: AppSpace.s2),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: all <= 0 ? 0 : (packed / all).clamp(0.0, 1.0),
              minHeight: 8,
              color: scheme.primary,
              backgroundColor: scheme.borderStrong,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
          ),
          const SizedBox(height: AppSpace.s1),
          Text(
            [
              '${packQty(packed)} of ${packQty(all)} packed',
              if (cases > 0) 'in $cases ${cases == 1 ? 'case' : 'cases'}',
            ].join(' '),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.textMuted),
          ),
        ],
      ),
    );
  });
}

class _Filters extends GetView<PackingSlipFormController> {
  const _Filters();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
    child: Obx(
      () => Row(
        children: [
          for (final label in const ['Pending', 'Completed', 'All'])
            Padding(
              padding: const EdgeInsets.only(right: AppSpace.s2),
              child: SelectableFilterChip(
                label: label,
                // Rows, as listed below, not invoice serials.
                count: (controller.linkedDeliveryNote.value?.items ?? const [])
                    .where((row) => controller.isRowIn(label, row))
                    .length,
                selected: controller.shownFilter == label,
                onSelected: (selected) {
                  if (selected) controller.setFilter(label);
                },
              ),
            ),
        ],
      ),
    ),
  );
}

class _EmptyCase extends StatelessWidget {
  const _EmptyCase({
    required this.label,
    required this.canPack,
    required this.canTap,
  });

  final String label;
  final bool canPack;

  /// Rows that can be packed are listed below.
  final bool canTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.all(AppSpace.s4),
      padding: const EdgeInsets.all(AppSpace.s6),
      decoration: BoxDecoration(
        color: scheme.subtle,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.borderStrong),
      ),
      child: Column(
        children: [
          Text(
            '$label is empty',
            textAlign: TextAlign.center,
            style: text.titleSmall?.copyWith(color: scheme.text),
          ),
          if (canPack)
            Text(
              canTap
                  ? 'Scan the first item, or tap one below.'
                  : 'Scan the first item.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: scheme.textMuted),
            ),
        ],
      ),
    );
  }
}

/// What the open case holds of one item.
class _CaseRow extends GetView<PackingSlipFormController> {
  const _CaseRow(
    this.item, {
    required this.showQty,
    required this.labelled,
    required this.heading,
    required this.showGroup,
  });

  final PackingSlipItem item;
  final bool showQty;
  final bool labelled;

  /// The name in the heading above; the item's own is shown when it differs.
  final String heading;

  /// The heading has no Item Group for all its rows.
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    final variantOf = controller.variantOf(item);
    final itemGroup = showGroup ? controller.itemGroupOf(item) : '';
    // With large text the quantity goes below, so that codes stay whole.
    final qtyBelow = showQty && isLargeText(context);
    final qty = PackingFigure(
      'Qty',
      packQty(item.qty),
      item.uom,
      labelled: labelled,
      strong: true,
      inline: qtyBelow,
    );
    final edit = Obx(
      () => controller.isDraft
          ? Padding(
              padding: const EdgeInsets.only(left: AppSpace.s3),
              child: Icon(
                Icons.edit_outlined,
                size: 20,
                color: context.scheme.textMuted,
                semanticLabel: 'Change quantity',
              ),
            )
          : const SizedBox.shrink(),
    );
    return Material(
      color: context.scheme.fg,
      child: PackingRowShell(
        dnDetail: item.dnDetail,
        item: item,
        onTap: () => controller.editItem(item),
        child: PackingNested(
          child: Row(
            children: [
              _ItemImage(item),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PackingField(
                      'Item Code',
                      item.itemCode,
                      labelled: labelled,
                      strong: true,
                    ),
                    for (final (label, value) in [
                      if (!sameItemName(item.itemName, heading))
                        ('Item Name', item.itemName),
                      ('Variant Of', variantOf),
                      ('Item Group', itemGroup),
                      ('Batch No', item.batchNo),
                    ])
                      if (value.isNotEmpty)
                        PackingField(label, value, labelled: labelled),
                    if (qtyBelow)
                      Row(
                        children: [
                          Expanded(child: qty),
                          edit,
                        ],
                      ),
                  ],
                ),
              ),
              if (showQty && !qtyBelow) ...[
                const SizedBox(width: AppSpace.s3),
                qty,
              ],
              if (!qtyBelow) edit,
            ],
          ),
        ),
      ),
    );
  }
}

/// The Item Image; a tap shows it large. Initials for an item without one.
class _ItemImage extends GetView<PackingSlipFormController> {
  const _ItemImage(this.item);

  final PackingSlipItem item;

  @override
  Widget build(BuildContext context) => Obx(() {
    final url = controller.itemImageOf(item);
    final image = ItemThumbnail(
      imageUrl: url,
      itemCode: item.itemCode,
      itemName: item.itemName,
      size: 48,
    );
    if (url == null) return ExcludeSemantics(child: image);
    return Semantics(
      container: true,
      button: true,
      label: 'Item Image',
      // A case can hold an item twice, and a hero's tag is its item code.
      child: HeroMode(enabled: false, child: image),
    );
  });
}
