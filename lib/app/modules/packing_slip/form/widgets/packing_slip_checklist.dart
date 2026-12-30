import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_case.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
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
        semanticLabel: '${it.label}, ${packQty(it.qty)} packed, ${it.status}',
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
    final filter = controller.shownFilter;
    final shown = controller.rowsIn(filter).entries.toList();
    return SliverMainAxisGroup(
      slivers: [
        const SliverToBoxAdapter(child: _Progress()),
        const SliverToBoxAdapter(child: _Filters()),
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s6),
              child: Text(
                filter != PackingSlipFormController.thisCase
                    ? 'No items to display.'
                    : controller.packingSlip.value!.items.isEmpty
                    ? '${controller.openCaseLabel} is empty.'
                    : 'What ${controller.openCaseLabel} holds is not linked '
                          'to the Delivery Note.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (_, index) => PackingSerialCard(
              key: ValueKey(shown[index].key),
              serial: shown[index].key,
              rows: shown[index].value,
            ),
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
    final left = controller.leftOnNote;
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
          for (final label in const [
            'Pending',
            PackingSlipFormController.thisCase,
            'Completed',
            'All',
          ])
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
