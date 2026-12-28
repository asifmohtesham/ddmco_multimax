import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/shared/pos_upload/item_group_card.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/global_widgets/barcode_input_widget.dart';
import 'package:multimax/app/modules/global_widgets/shake_on_trigger.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dn_link_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_other_slips_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_total_qty_bar.dart';

class PackingSlipFormScreen extends GetView<PackingSlipFormController> {
  const PackingSlipFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final slip       = controller.packingSlip.value;
      final isDirty    = controller.isDirty.value;
      final isSaving   = controller.isSaving.value;
      final saveResult = controller.saveResult.value;
      final isLoading  = controller.isLoading.value;

      return PopScope(
        canPop: !isDirty,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          await controller.confirmDiscard();
        },
        child: DefaultTabController(
          length: 2,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: NestedScrollView(
              headerSliverBuilder: (ctx, _) => [
                DocTypeFormHeader(
                  title:       slip?.name ?? 'Packing Slip',
                  docType:     'Packing Slip',
                  statusLabel: slip?.status,
                  canSave:     isDirty,
                  docStatus:   slip?.docstatus ?? 0,
                  isSaving:    isSaving,
                  saveResult:  saveResult,
                  onSave: slip?.docstatus == 0
                      ? controller.saveDocument
                      : null,
                  onReload: (controller.mode != 'new' && !isDirty)
                      ? controller.reloadDocument
                      : null,
                  extraActions: [
                    RealtimeSyncStatusIcon(
                      isConnected: controller.isRealtimeConnected,
                      isSyncing:   controller.isRemoteSyncing,
                    ),
                  ],
                  bottom: const TabBar(
                    tabs: [
                      Tab(text: 'Details'),
                      Tab(text: 'Items'),
                    ],
                  ),
                ),
              ],
              body: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : slip == null
                      ? const Center(child: Text('Document not found'))
                      : TabBarView(
                          children: [
                            _buildDetailsView(slip),
                            _buildItemsView(slip),
                          ],
                        ),
            ),
          ),
        ),
      );
    });
  }

  // ── Details tab ────────────────────────────────────────────────────────────────

  Widget _buildDetailsView(PackingSlip slip) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        children: [
          _buildSectionCard(
            title: 'General Information',
            children: [
              if (slip.name != 'New Packing Slip') ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                        child: Text(slip.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16))),
                    StatusPill(status: slip.status),
                  ],
                ),
                const Divider(height: 24),
              ],
              TextFormField(
                key:          ValueKey(slip.customer),
                initialValue: slip.customer ?? '',
                readOnly:     true,
                decoration:   const InputDecoration(
                  labelText:  'Customer',
                  border:     OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                  // fill comes from the themed InputDecorationTheme; a
                  // hardcoded white fill hides the text in dark mode.
                  filled:     true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSectionCard(
            title: 'Package Details',
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: slip.fromCaseNo?.toString() ?? '',
                      readOnly: true,
                      decoration: const InputDecoration(
                          labelText: 'From Case No',
                          border:    OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      initialValue: slip.toCaseNo?.toString() ?? '',
                      readOnly: true,
                      decoration: const InputDecoration(
                          labelText: 'To Case No',
                          border:    OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSectionCard(
            title: 'References',
            children: [
              TextFormField(
                initialValue: slip.deliveryNote,
                readOnly:     true,
                decoration:   const InputDecoration(
                  labelText:  'Delivery Note',
                  prefixIcon: Icon(Icons.description_outlined),
                  border:     OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: slip.customPoNo ?? '',
                readOnly:     true,
                decoration:   const InputDecoration(
                  labelText:  'PO Number',
                  prefixIcon: Icon(Icons.receipt_long),
                  border:     OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard(
          {required String title, required List<Widget> children}) =>
      DocSectionCard(
        title: title,
        margin: EdgeInsets.zero,
        children: children,
      );

  // ── Items tab ───────────────────────────────────────────────────────────────────

  Widget _buildItemsView(PackingSlip slip) {
    log(
      'DataWedge worker active: ${controller.scanWorkerActive}',
      name: 'PackingSlipScreen',
    );

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
              horizontal: 16.0, vertical: 8.0),
          child: Obx(() => Row(
                children: [
                  _buildFilterChip('All',       controller.allCount),
                  const SizedBox(width: 8),
                  _buildFilterChip('Pending',   controller.pendingCount),
                  const SizedBox(width: 8),
                  _buildFilterChip('Completed', controller.completedCount),
                ],
              )),
        ),
        const Divider(height: 1),
        const PackingSlipOtherSlipsBanner(),
        const PackingSlipDnLinkBanner(),
        Expanded(
          child: Obx(() {
            final visibleGroups = controller.visibleGroupKeys;
            if (visibleGroups.isEmpty) {
              return const Center(child: Text('No items to display.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.only(
                  top: 8.0,
                  bottom: 80.0,
                  left: 8.0,
                  right: 8.0),
              itemCount: visibleGroups.length,
              itemBuilder: (context, index) {
                final serial       = visibleGroups[index];
                final totalRequired =
                    controller.getTotalDnQtyForSerial(serial);

                String itemName =
                    controller.getPosItemName(serial);
                if (itemName.isEmpty) {
                  final dnItems =
                      controller.getDnItemsForSerial(serial);
                  itemName = dnItems.isNotEmpty
                      ? (dnItems.first.itemName ?? '')
                      : 'Unknown Item';
                }

                final sectionItems =
                    controller.getDnItemsForSerial(serial);

                return Obx(() {
                  final isExpanded =
                      controller.expandedInvoice.value == serial;
                  return ItemGroupCard(
                    isExpanded: isExpanded,
                    serialNo:   int.tryParse(serial) ?? 0,
                    itemName:   itemName,
                    rate:       0.0,
                    posUploadQty:
                        controller.getPosUploadQtyForSerial(serial),
                    posUploadQtyLabel: 'POS Qty',
                    totalQty:   totalRequired,
                    totalQtyLabel:   'DN Qty',
                    // Read in this Obx: the other slips arrive later.
                    scannedQty: controller.getGlobalPackedQty(serial),
                    scannedQtyLabel: 'PS Qty',
                    unit:       controller.getUomForSerial(serial),
                    onToggle: () =>
                        controller.toggleInvoiceExpand(serial),
                    children: sectionItems.map((dnItem) {
                      final reqQty    =
                          dnItem.qty;
                      final packedQty =
                          controller.getPackedQtyForDnItem(dnItem.name);
                      final currentSlipItem =
                          controller.getCurrentSlipItem(dnItem.name);
                      return _buildChecklistRow(
                          dnItem, reqQty, packedQty, currentSlipItem);
                    }).toList(),
                  );
                });
              },
            );
          }),
        ),
        PackingSlipTotalQtyBar(slip: slip),
        if (slip.docstatus == 0)
          Obx(() {
                if (controller.isItemSheetOpen.value) {
                  return const SizedBox.shrink();
                }
                return ShakeOnTrigger(
                  trigger: controller.shakeTrigger.value,
                  child: BarcodeInputWidget(
                    onScan:      (code) => controller.scanBarcode(code),
                    isLoading:   controller.isScanning.value,
                    hintText:    'Scan Item / Batch',
                    controller:  controller.barcodeController,
                    activeRoute: AppRoutes.PACKING_SLIP_FORM,
                  ),
                );
              }),
        Builder(builder: (ctx) =>
            SizedBox(height: MediaQuery.viewInsetsOf(ctx).bottom)),
      ],
    );
  }

  // ── Checklist row ──────────────────────────────────────────────────────────────
  //
  // Intentionally NOT migrated to DocItemCard. The PS row is a bespoke
  // DN-linked checklist entry (packed vs required qty, edit-on-tap sheet,
  // custom status icon) that is semantically distinct from the generic
  // DocItemCard used by PO / PR / SE / DN. Forcing it in would reduce UX.

  Widget _buildChecklistRow(
    dynamic dnItem,
    double reqQty,
    double packedQty,
    PackingSlipItem? currentItem,
  ) {
    final bool isComplete      = packedQty >= reqQty;
    final bool isInCurrentSlip = currentItem != null;
    final bool canEdit         =
        controller.packingSlip.value?.docstatus == 0;

    return Builder(builder: (context) {
      final scheme = context.scheme;
      final cs = Theme.of(context).colorScheme;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final greenInk = isDark ? AppColors.green300 : AppColors.green700;
      final orangeInk = isDark ? AppColors.orange300 : AppColors.orange700;

      return Obx(() {
      final isLoadingThis =
          controller.waitingForDnDetail.value == dnItem.name ||
          (controller.isLoadingItemEdit.value &&
              controller.loadingForItemName.value ==
                  (currentItem?.name ?? ''));
      final isHighlighted =
          controller.recentlyPackedDnDetail.value == dnItem.name;

      final inner = InkWell(
        onTap: () {
          if (isInCurrentSlip) {
            controller.isLoadingItemEdit.value  = true;
            controller.loadingForItemName.value = currentItem.name;
            controller.editItem(currentItem);
            controller.isLoadingItemEdit.value  = false;
            controller.loadingForItemName.value = null;
          } else {
            if (canEdit) controller.prepareSheetForAdd(dnItem);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              // Status icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isComplete
                      ? AppColors.green500.withValues(alpha: 0.13)
                      : (packedQty > 0
                          ? AppColors.orange500.withValues(alpha: 0.13)
                          : scheme.subtle),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isComplete
                      ? Icons.check
                      : Icons.inventory_2_outlined,
                  size:  16,
                  color: isComplete
                      ? greenInk
                      : (packedQty > 0 ? orangeInk : scheme.textMuted),
                ),
              ),
              const SizedBox(width: 12),

              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dnItem.itemCode,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14),
                    ),
                    Text(
                      dnItem.itemName,
                      style: TextStyle(
                          fontSize: 12, color: scheme.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (dnItem.idx != null && dnItem.idx! > 0)
                      Text(
                        'Row #${dnItem.idx}',
                        style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? AppColors.blue300
                                : AppColors.blue700),
                      ),
                    if (dnItem.batchNo != null)
                      Text(
                        'Batch: ${dnItem.batchNo}',
                        style: TextStyle(
                            fontSize: 11, color: scheme.textMuted),
                      ),
                  ],
                ),
              ),

              // Progress
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${FormattingHelper.formatQty(packedQty)} / '
                    '${FormattingHelper.formatQty(reqQty)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isComplete ? greenInk : cs.onSurface,
                    ),
                  ),
                  Text(
                    dnItem.uom,
                    style: TextStyle(
                        fontSize: 11, color: scheme.textMuted),
                  ),
                ],
              ),

              // Edit chevron
              if (canEdit)
                Padding(
                  padding: const EdgeInsets.only(left: 8.0),
                  child: Icon(Icons.chevron_right,
                      size: 18, color: scheme.textMuted),
                ),
            ],
          ),
        ),
      );

      final Widget rowWidget = (isInCurrentSlip && canEdit)
          ? Dismissible(
              key:       ValueKey(currentItem.name),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) async {
                controller.deleteItem(currentItem);
                return false;
              },
              background: Container(
                alignment: Alignment.centerRight,
                padding:   const EdgeInsets.only(right: 20),
                color:     Colors.red.shade400,
                child:     const Icon(Icons.delete_outline,
                    color: Colors.white, size: 28),
              ),
              child: inner,
            )
          : inner;

      final Widget content = !isLoadingThis
          ? rowWidget
          : Stack(
              children: [
                rowWidget,
                Positioned.fill(
                  child: Container(
                    color: cs.surface.withValues(alpha: 0.65),
                    child: const Center(
                      child: SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                  ),
                ),
              ],
            );

      // Flash-then-fade the row that was just packed by a scan, mirroring
      // DocItemCard's isHighlighted tint (used by PO/PR/SE/DN).
      return AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        color: isHighlighted
            ? cs.tertiaryContainer.withValues(alpha: 0.35)
            : Colors.transparent,
        child: content,
      );
      });
    });
  }

  Widget _buildFilterChip(String label, int count) => SelectableFilterChip(
        label: label,
        count: count,
        selected: controller.itemFilter.value == label,
        onSelected: (selected) {
          if (selected) controller.setFilter(label);
        },
      );
}
