import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_linked_document.dart';
import 'package:multimax/app/shared/pos_upload/packing_widgets.dart';

/// The Delivery Note, what is packed of it, and its cases. A tap on a case
/// lists its lines.
class PosUploadPackingTab extends StatelessWidget {
  const PosUploadPackingTab({
    super.key,
    required this.controller,
    required this.onCase,
  });

  final PosUploadFormController controller;
  final ValueChanged<CaseOption> onCase;

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final packing = controller.packing.value;
    final slips = controller.packingSlips.toList();
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                PosUploadLinkedDocument(controller: controller),
                if (packing != null || controller.isLoadingPackingSlips.value)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: PackingSummaryBanner(
                      packing: packing,
                      failed: controller.packingSlipsFailed,
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          DecoratedSliver(
            decoration: BoxDecoration(
              color: scheme.fg,
              borderRadius: BorderRadius.circular(12),
              border: slips.isEmpty ? null : Border.all(color: scheme.border),
            ),
            sliver: SliverList.separated(
              itemCount: slips.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 1, color: scheme.border),
              itemBuilder: (context, index) {
                final slip = slips[index];
                final option = controller.caseOptions.firstWhereOrNull(
                  (option) => option.psName == slip.name,
                );
                if (option == null) return const SizedBox.shrink();
                final lines = {
                  for (final item in slip.items) item.customInvoiceSerialNumber,
                }.length;
                return _CaseRow(
                  label: option.label,
                  draft: slip.docstatus == 0,
                  figures:
                      '$lines ${lines == 1 ? 'line' : 'lines'} · '
                      '${PackingOverview.formatQty(option.totalQty)}',
                  onTap: () => onCase(option),
                );
              },
            ),
          ),
          if (slips.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'End of list',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: scheme.textMuted),
                ),
              ),
            ),
        ],
      ),
    );
  });
}

class _CaseRow extends StatelessWidget {
  const _CaseRow({
    required this.label,
    required this.draft,
    required this.figures,
    required this.onTap,
  });

  final String label;
  final bool draft;
  final String figures;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = context.scheme;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: scheme.textSubtle,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        label,
                        style: text.bodyLarge?.copyWith(color: scheme.text),
                      ),
                      StatusPill(
                        status: draft ? 'Draft' : 'Submitted',
                        compact: true,
                        wrapLabel: true,
                      ),
                      Text(
                        figures,
                        style: text.bodySmall?.copyWith(
                          color: scheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: scheme.textSubtle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
