import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_case.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/ps_serial_balance.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_cases_sheet.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';

/// The note's cases side by side, the open one marked and in view.
class PackingSlipCaseStrip extends GetView<PackingSlipFormController> {
  const PackingSlipCaseStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Material(
      color: scheme.fg,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.border)),
        ),
        padding: sideInsets(
          context,
        ).add(const EdgeInsets.symmetric(vertical: AppSpace.s1)),
        child: Row(
          children: [
            IconButton(
              tooltip: 'All cases',
              onPressed: showPackingCases,
              icon: const Icon(Icons.inventory_2_outlined),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Obx(
                  () => Row(
                    children: [
                      for (final it in controller.cases)
                        Padding(
                          key: ValueKey(it.slip),
                          padding: const EdgeInsets.only(right: AppSpace.s2),
                          child: _CaseChip(it),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Obx(
              () => IconButton(
                tooltip: 'New case',
                onPressed: controller.canStartNewCase
                    ? controller.newCase
                    : null,
                icon: controller.switchingTo.value == ''
                    ? const _SmallSpinner()
                    : const Icon(Icons.add),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallSpinner extends StatelessWidget {
  const _SmallSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

class _CaseChip extends StatefulWidget {
  const _CaseChip(this.it);

  final PackingCase it;

  @override
  State<_CaseChip> createState() => _CaseChipState();
}

class _CaseChipState extends State<_CaseChip> {
  final controller = Get.find<PackingSlipFormController>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Turning the phone changes how much of the strip fits.
    MediaQuery.sizeOf(context);
    if (widget.it.isOpen) _reveal();
  }

  @override
  void didUpdateWidget(_CaseChip old) {
    super.didUpdateWidget(old);
    if (widget.it.isOpen && !old.it.isOpen) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    // Only along the strip: ensureVisible would scroll the form as well.
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box != null) Scrollable.of(context).position.ensureVisible(box);
  });

  @override
  Widget build(BuildContext context) {
    final it = widget.it;
    return Obx(() {
      if (controller.switchingTo.value == it.slip) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
          child: Row(
            children: [
              const _SmallSpinner(),
              const SizedBox(width: AppSpace.s2),
              Text(it.label),
            ],
          ),
        );
      }
      return SelectableFilterChip(
        label: '${it.label} · ${packQty(it.qty)}',
        semanticLabel:
            '${it.label}, ${packQty(it.qty)} packed, ${it.status}',
        selected: it.isOpen,
        // The open one stays enabled: a tap on it does nothing.
        onSelected: it.isOpen || controller.canSwitchCase
            ? (_) => controller.openCase(it)
            : null,
      );
    });
  }
}

/// The whole Delivery Note by invoice serial, what is left first.
class PackingSlipChecklist extends GetView<PackingSlipFormController> {
  const PackingSlipChecklist({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    if (controller.linkedDeliveryNote.value == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final serials = controller.visibleGroupKeys;
    return SliverMainAxisGroup(
      slivers: [
        const SliverToBoxAdapter(child: _Progress()),
        const SliverToBoxAdapter(child: _Filters()),
        if (serials.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(AppSpace.s6),
              child: Center(child: Text('No items to display.')),
            ),
          )
        else
          SliverList.builder(
            itemCount: serials.length,
            itemBuilder: (_, index) =>
                _SerialGroup(key: ValueKey(serials[index]), serials[index]),
          ),
      ],
    );
  });
}

class _Progress extends GetView<PackingSlipFormController> {
  const _Progress();

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final all = controller.noteQty;
    final left = controller.unpackedRows.fold(0.0, (sum, it) => sum + it.left);
    final open = controller.packingSlip.value?.name;
    var here = 0.0;
    for (final row in controller.linkedDeliveryNote.value!.items) {
      here += controller.packedBySlip(row.name)[open] ?? 0;
    }
    final others = (all - left - here).clamp(0.0, all);
    int flex(double qty) => all <= 0 ? 0 : (qty / all * 1000).round();
    final otherColor = scheme.primary.withValues(alpha: 0.4);

    Widget legend(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpace.s1),
        Flexible(
          child: Text(
            label,
            style: text.bodySmall?.copyWith(color: scheme.textMuted),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s4,
        AppSpace.s4,
        AppSpace.s4,
        AppSpace.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            left <= 0
                ? 'Everything is in a case'
                : '${packQty(left)} of ${packQty(all)} left',
            style: text.titleMedium?.copyWith(
              color: scheme.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpace.s2),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.full),
              child: SizedBox(
                height: 8,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (qty, color) in [
                      (others, otherColor),
                      (here, scheme.primary),
                      (left, scheme.borderStrong),
                    ])
                      if (flex(qty) > 0)
                        Expanded(
                          flex: flex(qty),
                          child: ColoredBox(color: color),
                        ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s2),
          Wrap(
            spacing: AppSpace.s4,
            children: [
              legend(
                scheme.primary,
                '${controller.openCaseLabel}: ${packQty(here)}',
              ),
              legend(otherColor, 'Other cases: ${packQty(others)}'),
            ],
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
          for (final (label, count) in [
            ('Pending', controller.pendingCount),
            ('Completed', controller.completedCount),
            ('All', controller.allCount),
          ])
            Padding(
              padding: const EdgeInsets.only(right: AppSpace.s2),
              child: SelectableFilterChip(
                label: label,
                count: count,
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

class _SerialGroup extends GetView<PackingSlipFormController> {
  const _SerialGroup(this.serial, {super.key});

  final String serial;

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final rows = controller.getDnItemsForSerial(serial);
    // What is left first, each part in the order of the note.
    final sorted = [
      ...rows.where((row) => controller.leftOnRow(row) > 0),
      ...rows.where((row) => controller.leftOnRow(row) <= 0),
    ];
    final posName = controller.getPosItemName(serial);
    final name = posName.isNotEmpty ? posName : rows.firstOrNull?.itemName;
    final posQty = controller.getPosUploadQtyForSerial(serial);
    final warning = strapBuckleWarning(
      controller.linkedDeliveryNote.value?.items ?? const [],
      serial,
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(
        AppSpace.s3,
        AppSpace.s2,
        AppSpace.s3,
        0,
      ),
      color: scheme.fg,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: scheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: scheme.subtle,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4,
              vertical: AppSpace.s2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  serial == '0' && (name ?? '').isEmpty
                      ? 'No invoice serial'
                      : serialAndName(serial, name),
                  style: text.titleSmall?.copyWith(color: scheme.text),
                ),
                Text(
                  [
                    if (posQty != null) 'POS Qty ${packQty(posQty)}',
                    'DN Qty '
                        '${packQty(controller.getTotalDnQtyForSerial(serial))}',
                    'PS Qty ${packQty(controller.getGlobalPackedQty(serial))}',
                    controller.getUomForSerial(serial),
                  ].join(' · '),
                  style: text.bodySmall?.copyWith(color: scheme.textMuted),
                ),
                if (warning != null)
                  Text(
                    warning,
                    style: text.bodySmall?.copyWith(
                      color: warnInk(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          for (final (index, row) in sorted.indexed) ...[
            if (index > 0) const Divider(height: 1),
            PackingNoteRow(key: ValueKey(row.name), row: row),
          ],
        ],
      ),
    );
  });
}
