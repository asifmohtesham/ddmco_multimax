import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dn_link_banner.dart';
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

  @override
  Widget build(BuildContext context) => Obx(() {
    final items = controller.packingSlip.value!.items;
    // The last one packed stays in sight however full the case is.
    final shown = controller.rowsLastPackedFirst;
    final toReveal = shown.firstWhereOrNull((it) => it.dnDetail == _toReveal);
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
                ),
              for (final (index, item) in shown.indexed) ...[
                if (index > 0) const Divider(height: 1),
                _CaseRow(
                  item,
                  key: identical(item, toReveal) ? _revealed : null,
                ),
              ],
            ],
          ),
        ),
        if (hasNote) ...[
          const SliverToBoxAdapter(child: _Progress()),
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
              itemBuilder: (_, index) => PackingSerialCard(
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

/// What the open case holds, what is left of the note, and how far it is.
class _Progress extends GetView<PackingSlipFormController> {
  const _Progress();

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final all = controller.noteQty;
    final left = controller.leftOnNote;
    final here = packQty(controller.packingSlip.value!.totalQty);
    final rest = left <= 0
        ? 'nothing left to pack'
        : '${packQty(left)} of ${packQty(all)} left';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s4,
        AppSpace.s4,
        AppSpace.s4,
        AppSpace.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${controller.openCaseLabel}: $here · $rest',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: scheme.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpace.s2),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: all <= 0 ? 0 : ((all - left) / all).clamp(0.0, 1.0),
              minHeight: 8,
              color: scheme.primary,
              backgroundColor: scheme.borderStrong,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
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
  const _CaseRow(this.item, {super.key});

  final PackingSlipItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall?.copyWith(color: scheme.textMuted);
    final about = serialAndName(item.customInvoiceSerialNumber, item.itemName);
    final variantOf = controller.variantOf(item);
    final itemGroup = controller.itemGroupOf(item);
    return Material(
      color: scheme.fg,
      child: PackingRowShell(
        dnDetail: item.dnDetail,
        item: item,
        onTap: () => controller.editItem(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s4,
            vertical: AppSpace.s3,
          ),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      packQty(item.qty),
                      style: text.titleLarge?.copyWith(
                        color: scheme.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.uom.isNotEmpty) Text(item.uom, style: small),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // As in the item sheet.
                    Wrap(
                      spacing: AppSpace.s2,
                      runSpacing: AppSpace.s1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          [
                            item.itemCode,
                            if (variantOf.isNotEmpty) variantOf,
                          ].join(' · '),
                          style: text.titleSmall?.copyWith(color: scheme.text),
                        ),
                        if (itemGroup.isNotEmpty) PackingTag(itemGroup),
                      ],
                    ),
                    if (about.isNotEmpty) Text(about, style: small),
                    if (item.batchNo.isNotEmpty)
                      Text('Batch: ${item.batchNo}', style: small),
                  ],
                ),
              ),
              Obx(
                () => controller.isDraft
                    ? Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: scheme.textMuted,
                        semanticLabel: 'Change quantity',
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
