import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_case.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';

/// Lists the note's cases; opens the one picked, or a new one.
Future<void> showPackingCases() async {
  final controller = Get.find<PackingSlipFormController>();
  final open = await Get.bottomSheet<Future<void> Function()>(
    const SheetStatusBarGap(child: _CasesSheet()),
    isScrollControlled: true,
  );
  if (open != null && !controller.isClosed) await open();
}

class _CasesSheet extends GetView<PackingSlipFormController> {
  const _CasesSheet();

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: scheme.fg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Obx(() {
          final cases = controller.cases;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.s4),
                child: Text(
                  'Cases of ${controller.packingSlip.value?.deliveryNote}',
                  style: text.titleLarge?.copyWith(color: scheme.text),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: cases.length,
                  itemBuilder: (context, index) =>
                      _row(context, cases[index]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpace.s4),
                child: FilledButton.icon(
                  onPressed: controller.canStartNewCase
                      ? () => Navigator.of(context).pop(controller.newCase)
                      : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New case'),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _row(BuildContext context, PackingCase it) {
    final scheme = context.scheme;
    return ListTile(
      selected: it.isOpen,
      leading: Icon(
        it.isOpen ? Icons.radio_button_checked : Icons.radio_button_off,
        semanticLabel: it.isOpen ? 'Open' : null,
      ),
      title: Wrap(
        spacing: AppSpace.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(it.label, style: TextStyle(color: scheme.text)),
          StatusPill(status: it.status),
        ],
      ),
      subtitle: Text(it.slip, style: TextStyle(color: scheme.textMuted)),
      trailing: Text(
        packQty(it.qty),
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(color: scheme.text),
      ),
      onTap: () => Navigator.of(context).pop(
        it.isOpen ? null : () => controller.openCase(it),
      ),
    );
  }
}
