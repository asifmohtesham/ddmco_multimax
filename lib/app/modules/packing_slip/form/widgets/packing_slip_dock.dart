import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/barcode_input_widget.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/form_bottom_dock.dart';
import 'package:multimax/app/modules/global_widgets/shake_on_trigger.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';

/// Under the form: what the open case holds, Save and the scan field.
class PackingSlipDock extends GetView<PackingSlipFormController> {
  const PackingSlipDock({super.key, this.withSave = true});

  /// Off where Save is in the header.
  final bool withSave;

  @override
  Widget build(BuildContext context) {
    // The keyboard leaves little room: only the scan field stays.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    // Two rows would take a third of a phone on its side.
    final sideways = MediaQuery.orientationOf(context) == Orientation.landscape;
    return Obx(() {
      final isDraft = controller.isDraft;
      if (typing && !isDraft) return const SizedBox.shrink();
      final scanField = isDraft && !controller.isItemSheetOpen.value
          ? ShakeOnTrigger(
              trigger: controller.shakeTrigger.value,
              child: BarcodeInputWidget(
                isDocked: true,
                onScan: controller.scanBarcode,
                isLoading:
                    controller.isScanning.value ||
                    controller.switchingTo.value != null,
                hintText: 'Scan Item / Batch',
                controller: controller.barcodeController,
                activeRoute: AppRoutes.PACKING_SLIP_FORM,
              ),
            )
          : null;
      if (sideways) {
        return FormBottomDock(
          child: SafeArea(
            top: false,
            bottom: false,
            child: Row(
              children: [
                if (!typing) Expanded(child: _TotalAndSave(withSave)),
                if (!typing && scanField != null)
                  const SizedBox(width: AppSpace.s4),
                if (scanField != null) Expanded(child: scanField),
              ],
            ),
          ),
        );
      }
      return FormBottomDock(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!typing) _TotalAndSave(withSave),
            if (scanField != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s2),
                child: scanField,
              ),
          ],
        ),
      );
    });
  }
}

class _TotalAndSave extends GetView<PackingSlipFormController> {
  const _TotalAndSave(this.withSave);

  final bool withSave;

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final slip = controller.packingSlip.value!;
    final result = controller.saveResult.value;
    final unsaved = controller.isDirty.value && controller.hasUnsavedRows;
    // A new case has nothing to save before its first item.
    final toSave = unsaved || controller.mode == 'new';
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Qty in ${controller.openCaseLabel}',
                  style: text.bodySmall?.copyWith(color: scheme.textMuted),
                ),
                Text(
                  packQty(slip.totalQty),
                  style: text.titleLarge?.copyWith(
                    color: scheme.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (withSave && slip.docstatus == 0) ...[
          const SizedBox(width: AppSpace.s3),
          AsyncFilledButton(
            busy: controller.isSaving,
            enabled: unsaved && controller.switchingTo.value == null,
            onPressed: controller.saveDocument,
            icon: Icon(switch (result) {
              SaveResult.error => Icons.error_outline,
              _ => toSave ? Icons.save_outlined : Icons.check,
            }, size: 18),
            label: result == SaveResult.error
                ? 'Not saved'
                : toSave
                ? 'Save'
                : 'Saved',
            loadingLabel: 'Saving…',
          ),
        ],
      ],
    );
  });
}
