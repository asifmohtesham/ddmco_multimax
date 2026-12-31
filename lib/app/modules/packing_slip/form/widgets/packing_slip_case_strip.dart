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
                      for (final (index, it) in controller.cases.indexed)
                        Padding(
                          key: ValueKey(it.slip),
                          padding: const EdgeInsets.only(right: AppSpace.s2),
                          child: _CaseChip(it, index),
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
  const _CaseChip(this.it, this.index);

  final PackingCase it;

  /// Its place in the strip.
  final int index;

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
    // The other cases are read after the open one, and push it aside.
    final moved = widget.index != old.index;
    if (widget.it.isOpen && (!old.it.isOpen || moved)) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    // Only along the strip: ensureVisible would scroll the form as well.
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box == null) return;
    // In the middle: the chips still change width as the tick moves over.
    Scrollable.of(context).position.ensureVisible(box, alignment: 0.5);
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
