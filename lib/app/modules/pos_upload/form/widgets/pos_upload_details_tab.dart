import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_customer_note.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_form_parts.dart';
import 'package:multimax/app/modules/pos_upload/widgets/pos_upload_timeline.dart';
import 'package:multimax/app/shared/pos_upload/packing_widgets.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';

class PosUploadDetailsTab extends StatefulWidget {
  final PosUploadFormController controller;
  const PosUploadDetailsTab({required this.controller});

  @override
  State<PosUploadDetailsTab> createState() => _PosUploadDetailsTabState();
}

class _PosUploadDetailsTabState extends State<PosUploadDetailsTab> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _qtyCtrl;
  late final Worker _posUploadWorker;

  @override
  void initState() {
    super.initState();
    final ctrl = widget.controller;
    final upload = ctrl.posUpload.value;

    _amountCtrl = TextEditingController(
      text: PosUploadFormController.fmtAmount(upload?.totalAmount),
    );
    _qtyCtrl = TextEditingController(
      text: PosUploadFormController.fmtQty(upload?.totalQty),
    );

    // Sync text controllers when the document is reloaded (fix #2)
    _posUploadWorker = ever(ctrl.posUpload, (PosUpload? updated) {
      if (updated == null) return;
      _amountCtrl.text = PosUploadFormController.fmtAmount(updated.totalAmount);
      _qtyCtrl.text = PosUploadFormController.fmtQty(updated.totalQty);
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _qtyCtrl.dispose();
    _posUploadWorker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final cs = Theme.of(context).colorScheme;

    return Obx(() {
      final upload = ctrl.posUpload.value;
      if (upload == null) return const SizedBox.shrink();

      const manualStatuses = PosUploadFormController.manualStatusOptions;
      final canEditStatus = ctrl.canEditStatus;
      final returnReason = upload.returnReason;
      final customerNote = posUploadCustomerNote(upload);

      // ── Linked-doc banner ─────────────────────────────────────────────────
      // Status ramp inks (x700 light / x300 dark) — the x500 bases fall
      // below 4.5:1 as banner text on light surfaces.
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final orangeInk = isDark ? AppColors.orange300 : AppColors.orange700;
      final greenInk = isDark ? AppColors.green300 : AppColors.green700;
      final deliveryLink = ctrl.linkedDeliveryNote.value;
      Widget? linkedBanner;
      if (ctrl.isLoadingLinked.value) {
        linkedBanner = PosUploadStatusBanner(
          icon: Icons.sync,
          color: orangeInk,
          text: 'Fetching linked document…',
          isSpinning: true,
        );
      } else if (deliveryLink?.notice case final notice?) {
        linkedBanner = PosUploadStatusBanner(
          icon: Icons.local_shipping_outlined,
          color: orangeInk,
          text: notice,
        );
      } else if (ctrl.linkedDocType.value != LinkedDocType.none &&
          ctrl.linkedDocName.value.isNotEmpty) {
        final isDelivery =
            ctrl.linkedDocType.value == LinkedDocType.deliveryNote;
        final label = isDelivery ? 'Delivery Note' : 'Stock Entry';
        final linkedName = ctrl.linkedDocName.value;
        linkedBanner = PosUploadStatusBanner(
          icon: isDelivery
              ? Icons.local_shipping_outlined
              : Icons.inventory_2_outlined,
          color: greenInk,
          text: '$label: $linkedName',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isDelivery && deliveryLink != null)
                StatusPill(
                  status: deliveryLink.isDraft ? 'Draft' : 'Submitted',
                  compact: true,
                  wrapLabel: true,
                ),
              Icon(Icons.chevron_right, size: 16, color: greenInk),
            ],
          ),
          onTap: () {
            if (isDelivery) {
              Get.toNamed(
                AppRoutes.DELIVERY_NOTE_FORM,
                arguments: {'name': linkedName, 'mode': 'edit'},
              );
            } else {
              GlobalSnackbar.info(message: 'Navigate to $linkedName');
            }
          },
        );
      }

      // ── Packing Slip banner ───────────────────────────────────────────────
      Widget? psBanner;
      final packing = ctrl.packing.value;
      if (packing != null || ctrl.isLoadingPackingSlips.value) {
        psBanner = PackingSummaryBanner(
          packing: packing,
          failed: ctrl.packingSlipsFailed,
        );
      }

      final orderProgress = ctrl.orderProgress;

      return RefreshIndicator(
        // Fix #12 — pull-to-refresh
        onRefresh: ctrl.reloadDocument,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (linkedBanner != null) ...[
                linkedBanner,
                const SizedBox(height: 8),
              ],
              if (orderProgress != null) ...[
                OrderProgressCard(progress: orderProgress),
                SizedBox(height: psBanner == null ? 16 : 8),
              ],
              if (psBanner != null) ...[psBanner, const SizedBox(height: 16)],

              PosUploadReadOnlyField(label: 'Name', value: upload.name),
              const SizedBox(height: 16),

              // Fix #13 — explicit fillColor on Customer field
              TextFormField(
                // Keyed by the link: a reload that links the customer repaints
                // the note under the field.
                key: ValueKey('customer-${upload.customerLink}'),
                initialValue: upload.customer,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Customer',
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  prefixIcon: const Icon(Icons.person_outline),
                  helperText: customerNote?.text,
                  helperMaxLines: 3,
                  helperStyle: customerNote?.warning == true
                      ? TextStyle(color: context.warningInk)
                      : null,
                ),
              ),
              const SizedBox(height: 16),

              TextFormField(
                initialValue: upload.date,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Date',
                  border: OutlineInputBorder(),
                  suffixIcon: Icon(Icons.calendar_today),
                ),
              ),
              const SizedBox(height: 16),

              if (manualStatuses.contains(upload.status))
                // The key re-syncs the field to the authoritative status after
                // a reload or a failed update.
                DropdownButtonFormField<String>(
                  key: ValueKey(
                    'status-${upload.status}-${ctrl.statusEditRevision.value}',
                  ),
                  // ignore: deprecated_member_use
                  value: upload.status,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Status',
                    border: const OutlineInputBorder(),
                    filled: !canEditStatus,
                    fillColor: cs.surfaceContainerHighest,
                    suffixIcon: ctrl.isSaving.value
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : canEditStatus
                        ? null
                        : Icon(
                            Icons.lock,
                            size: 16,
                            color: context.scheme.textSubtle,
                          ),
                  ),
                  items: manualStatuses
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: canEditStatus
                      ? (v) {
                          if (v != null) ctrl.updateStatus(v);
                        }
                      : null,
                )
              else
                PosUploadReadOnlyField(
                  key: ValueKey('read-only-status-${upload.status}'),
                  label: 'Status',
                  value: upload.status,
                ),
              const SizedBox(height: 16),
              if (returnReason != null) ...[
                PosUploadReadOnlyField(
                  key: ValueKey('return-reason-$returnReason'),
                  label: 'Return Reason',
                  value: returnReason,
                ),
                const SizedBox(height: 16),
              ],

              // Fix #14 — formatted amounts
              TextFormField(
                controller: _amountCtrl,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Total Amount',
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  suffixIcon: const Icon(
                    Icons.lock,
                    size: 16,
                    color: Colors.grey,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _qtyCtrl,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Total Quantity',
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  suffixIcon: const Icon(
                    Icons.lock,
                    size: 16,
                    color: Colors.grey,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Progress timeline ────────────────────────────────────────
              const Divider(height: 1),
              const SizedBox(height: 16),
              Text(
                'Progress',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              PosUploadTimeline(checkpoints: _buildCheckpoints(ctrl, upload)),
              const SizedBox(height: 24),
            ],
          ),
        ),
      );
    });
  }

  /// Reads the controller's linked-doc / packing-slip state and produces the
  /// timeline checkpoints. Called inside the tab's [Obx] so every observable
  /// touched here re-triggers a rebuild.
  List<TimelineCheckpoint> _buildCheckpoints(
    PosUploadFormController ctrl,
    PosUpload upload,
  ) {
    final prefix = upload.name.length >= 2
        ? upload.name.substring(0, 2).toUpperCase()
        : '';
    final isStockEntryUpload = prefix == 'MX' || prefix == 'KX';

    final slips = ctrl.packingSlips;
    final earliestPsCreation = slips.isEmpty
        ? null
        : slips
              .map((p) => p.creation)
              .where((c) => c.isNotEmpty)
              .fold<String?>(
                null,
                (min, c) => (min == null || c.compareTo(min) < 0) ? c : min,
              );

    final hasLinkedDoc = isStockEntryUpload
        ? (ctrl.linkedDocType.value == LinkedDocType.stockEntry &&
              ctrl.linkedDocName.value.isNotEmpty)
        : ctrl.deliveryNote.value != null;

    return buildPosUploadTimeline(
      isStockEntryUpload: isStockEntryUpload,
      posUploadCreation: upload.creation,
      itemCount: upload.items.length,
      isLoadingLinked: ctrl.isLoadingLinked.value,
      hasLinkedDoc: hasLinkedDoc,
      linkedDocName: ctrl.linkedDocName.value,
      linkedDocCreation: ctrl.linkedDocCreation.value,
      // The figures of the Order Progress card, not the note's own total, which
      // counts buckles, loops and tags as well.
      orderedQty: ctrl.lineOverview.value?.ordered ?? upload.totalQty,
      deliveredQty:
          ctrl.lineOverview.value?.picked ?? ctrl.deliveryNote.value?.totalQty,
      isLoadingPackingSlips: ctrl.isLoadingPackingSlips.value,
      packingSlipCount: slips.length,
      earliestPackingSlipCreation: earliestPsCreation,
      packingSummary: ctrl.packing.value?.summary,
      deliveryDocInfo: ctrl.posDeliveryDocinfo.value,
    );
  }
}
