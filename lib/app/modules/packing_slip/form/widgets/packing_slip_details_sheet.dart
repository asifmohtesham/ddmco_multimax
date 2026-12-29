import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/doc_detail_row.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';

/// The fields of the open Packing Slip that packing does not need in view.
Future<void> showPackingSlipDetails() => Get.bottomSheet<void>(
  const SheetStatusBarGap(child: _DetailsSheet()),
  isScrollControlled: true,
);

class _DetailsSheet extends GetView<PackingSlipFormController> {
  const _DetailsSheet();

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Material(
      color: scheme.fg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Obx(() {
          final slip = controller.packingSlip.value;
          if (slip == null) return const SizedBox.shrink();
          // Frappe sends fractions of a second.
          String time(String at) => at.split('.').first;
          final isNew = controller.mode == 'new';
          final rows = [
            ('Customer', slip.customer, false),
            ('From Case No', slip.fromCaseNo?.toString(), false),
            ('To Case No', slip.toCaseNo?.toString(), false),
            ('Total Qty', packQty(slip.totalQty), false),
            ('Delivery Note', slip.deliveryNote, true),
            ('PO Number', slip.customPoNo, true),
            if (!isNew) ...[
              ('Owner', slip.owner, false),
              ('Created', time(slip.creation), false),
              ('Modified', time(slip.modified), false),
            ],
          ];
          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppSpace.s2,
                  runSpacing: AppSpace.s1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      slip.name,
                      style: Theme.of(
                        context,
                      ).textTheme.titleLarge?.copyWith(color: scheme.text),
                    ),
                    StatusPill(status: slip.status),
                  ],
                ),
                const SizedBox(height: AppSpace.s2),
                for (final (label, value, copy) in rows)
                  if (value != null && value.isNotEmpty) ...[
                    const Divider(height: 1),
                    DocDetailRow(
                      label: label,
                      value: value,
                      isCopyable: copy,
                      onCopy: () {
                        Clipboard.setData(ClipboardData(text: value));
                        GlobalSnackbar.success(message: '$label copied');
                      },
                    ),
                  ],
              ],
            ),
          );
        }),
      ),
    );
  }
}
