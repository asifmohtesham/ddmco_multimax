import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';

/// Total Qty of the open slip, fixed under the Items list.
///
/// The "PS Qty" on each group counts every slip of the Delivery Note, so this
/// says it is for this slip only. It does not change with the list filter.
class PackingSlipTotalQtyBar extends StatelessWidget {
  const PackingSlipTotalQtyBar({super.key, required this.slip});

  final PackingSlip slip;

  @override
  Widget build(BuildContext context) {
    // The form does not resize for the keyboard, so on a short phone the bar
    // would push the scan field under it.
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }

    final scheme = context.scheme;
    final style = Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
          color: scheme.text,
        );

    return Container(
      decoration: BoxDecoration(
        color: scheme.fg,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      // A draft has the scan field below it; otherwise this is the last thing
      // on the screen and must clear the system navigation bar.
      child: SafeArea(
        top: false,
        bottom: slip.docstatus != 0,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total Qty', style: style),
                      Text(
                        'In this packing slip',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(FormattingHelper.formatQty(slip.totalQty), style: style),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
