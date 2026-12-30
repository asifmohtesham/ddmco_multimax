// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/global_widgets/inline_banner.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_controller.dart';
import 'package:multimax/app/shared/item_card/doc_item_card.dart';
import 'package:multimax/app/shared/item_card/item_card_data.dart';
import 'package:multimax/app/modules/packing_slip/form/ps_serial_balance.dart';
import 'package:multimax/app/shared/pos_upload/item_group_card.dart';
import 'package:multimax/app/shared/pos_upload/packing_widgets.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';
import 'package:multimax/app/modules/global_widgets/doc_summary_row.dart';
import 'package:multimax/app/modules/global_widgets/link_choice_field.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/global_widgets/barcode_input_widget.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/modules/delivery_note/form/so_pick.dart';
import 'package:multimax/app/modules/delivery_note/form/widgets/so_pick_header.dart';

class DeliveryNoteFormScreen extends GetView<DeliveryNoteFormController> {
  const DeliveryNoteFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final note       = controller.deliveryNote.value;
      final isDirty    = controller.isDirty.value;
      final isSaving   = controller.isSaving.value;
      final saveResult = controller.saveResult.value;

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
                  title:       note?.name ?? 'Loading...',
                  docType:     'Delivery Note',
                  avoidSideInsets:   true,
                  collapseWhenShort: true,
                  statusLabel: note?.status,
                  canSave:    isDirty || (controller.mode == 'new' && note != null),
                  docStatus:  note?.docstatus ?? 0,
                  isSaving:   isSaving,
                  saveResult: saveResult,
                  onSave:     (note?.docstatus == 0) ? controller.saveDocument : null,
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
              body: Obx(() {
                final isLoading = controller.isLoading.value;
                if (isLoading && note == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (note == null) {
                  return const Center(child: Text('Delivery note not found.'));
                }
                return TabBarView(
                  children: [
                    _buildDetailsView(context, note),
                    _buildItemsView(context),
                  ],
                );
              }),
            ),
          ),
        ),
      );
    });
  }

  // ── Banner helper ─────────────────────────────────────────────────────────────

  Widget _buildBanner() {
    return Obx(() => Column(
          children: [
            InlineBanner(
              visible: controller.bannerVisible.value,
              message: controller.bannerMessage.value,
              type: controller.bannerType.value,
            ),
            InlineBanner(
              visible: controller.warehouseWarning.value.isNotEmpty,
              message: controller.warehouseWarning.value,
              type: BannerType.warning,
            ),
            InlineBanner(
              visible: controller.savedRackWarning.value.isNotEmpty,
              message: controller.savedRackWarning.value,
              type: BannerType.warning,
            ),
          ],
        ));
  }

  // ── Details tab ───────────────────────────────────────────────────────────────

  Widget _buildDetailsView(BuildContext context, DeliveryNote note) {
    final cs = Theme.of(context).colorScheme;
    final bool isEditable = note.docstatus == 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12.0) + sideInsets(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildBanner(),
          _buildSectionCard(
            context: context,
            title: 'General Information',
            children: [
              if (note.name != 'New Delivery Note') ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Delivery Note ID',
                              style: TextStyle(
                                  color: cs.onSurfaceVariant, fontSize: 12)),
                          Text(note.name,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: cs.onSurface)),
                        ],
                      ),
                    ),
                    StatusPill(
                        status: controller.isDirty.value
                            ? 'Not Saved'
                            : note.status),
                  ],
                ),
                const Divider(height: 24),
              ],
              Obx(() => TextFormField(
                    initialValue: note.customer,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Customer',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.person_outline),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 14),
                      filled: true,
                      fillColor: cs.surface,
                      errorText: controller.customerError.value,
                    ),
                  )),
            ],
          ),
          const SizedBox(height: 16),
          _buildSectionCard(
            context: context,
            title: 'Settings',
            children: [
              Obx(() {
                final current = controller.setWarehouse.value;
                final canEdit = isEditable && !controller.isSaving.value;
                return LinkChoiceField(
                  value: current,
                  labelText: 'Set Source Warehouse',
                  hintText: 'Select Warehouse',
                  prefixIcon: Icons.store,
                  choices: () => {
                    ...controller.warehouses,
                    if (current != null && current.isNotEmpty) current,
                  },
                  onSelected: canEdit ? controller.changeHeaderWarehouse : null,
                  // Empty is "no default warehouse".
                  onClear: () => controller.changeHeaderWarehouse(''),
                );
              }),
            ],
          ),
          const SizedBox(height: 16),
          if (controller.salesOrder.value != null) ...[
            _buildSectionCard(
              context: context,
              title: 'References',
              children: [
                TextFormField(
                  initialValue: controller.salesOrder.value!.name,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Sales Order',
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.receipt_long_outlined,
                        color: cs.secondary),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (note.poNo != null && note.poNo!.isNotEmpty)
            _buildSectionCard(
              context: context,
              title: 'References',
              children: [
                TextFormField(
                  initialValue: note.poNo,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Purchase Order (PO)',
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.receipt_long_outlined,
                        color: cs.secondary),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 14),
                  ),
                ),
              ],
            ),
          if (note.poNo != null && note.poNo!.isNotEmpty)
            const SizedBox(height: 16),
          _buildSectionCard(
            context: context,
            title: 'Schedule',
            children: [
              TextFormField(
                key: ValueKey(note.postingDate),
                initialValue: note.postingDate,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Posting Date',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSectionCard(
            context: context,
            title: 'Summary',
            children: [
              _buildSummaryRow(
                context,
                'Total Quantity',
                '${note.totalQty.toStringAsFixed(2)} Items',
              ),
              const Divider(),
              _buildSummaryRow(
                context,
                'Grand Total',
                '${FormattingHelper.getCurrencySymbol(note.currency)} '
                    '${note.grandTotal.toStringAsFixed(2)}',
                isBold: true,
              ),
            ],
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ── Items tab ─────────────────────────────────────────────────────────────────

  Widget _buildItemsView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Obx(() {
      // SO rows ship from their order line's warehouse, so the header
      // warehouse is optional there.
      if (!controller.isSoMode &&
          controller.items.isEmpty &&
          (controller.setWarehouse.value == null ||
              controller.setWarehouse.value!.isEmpty)) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.store_outlined,
                  size: 64, color: cs.outlineVariant),
              const SizedBox(height: 16),
              Text('Warehouse Not Selected',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: cs.onSurface)),
              const SizedBox(height: 8),
              Text(
                  'Please go to Details tab and set the Source Warehouse.',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ],
          ),
        );
      }

      return Column(
        children: [
          Padding(
            padding: sideInsets(context),
            child: Column(
              children: [
                _buildBanner(),
                if (controller.salesOrder.value != null)
                  SoPickHeader(
                    order:      controller.salesOrder.value!,
                    progress:   controller.soProgress,
                    isEditable: controller.deliveryNote.value?.docstatus == 0,
                    uploadName:
                        controller.uploadLink.value == SoUploadLink.linked
                            ? controller.posUpload.value?.name
                            : null,
                  ),
                if (controller.salesOrder.value != null &&
                    controller.deliveryNote.value?.docstatus == 0)
                  SoUploadLinkBanner(
                    link:     controller.uploadLink.value,
                    soPoNo:   controller.salesOrder.value!.poNo,
                    onAssign: controller.openVoucherAssignment,
                  ),
              ],
            ),
          ),

          // ── Filters ──────────────────────────────────────────────────────
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
                    horizontal: 16.0, vertical: 8.0) +
                sideInsets(context),
            child: Obx(() => Row(
                  children: [
                    _buildFilterChip('All', controller.allCount),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                        'Pending', controller.pendingCount),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                        'Completed', controller.completedCount),
                  ],
                )),
          ),
          const Divider(height: 1),

          // ── Item List ────────────────────────────────────────────────────
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value &&
                  controller.posUpload.value == null) {
                return const Center(child: CircularProgressIndicator());
              }

              final isEditable =
                  controller.deliveryNote.value?.docstatus == 0;
              final currentExpandedKey =
                  controller.expandedInvoice.value;
              final posUpload         = controller.posUpload.value;
              final deliveryNoteItems =
                  controller.deliveryNote.value?.items ?? [];
              final currency =
                  controller.deliveryNote.value?.currency;

              // ── Sales-Order-grouped list ─────────────────────────────
              final so = controller.salesOrder.value;
              if (so != null) {
                return _buildSoLineList(
                    context, so, deliveryNoteItems, isEditable, currency);
              }

              // ── Flat (non-POS) list ───────────────────────────────────
              if (posUpload == null) {
                if (deliveryNoteItems.isEmpty) {
                  return const Center(
                      child: Text('No items to display.'));
                }
                return _pullToRefresh(context, ListView.builder(
                  controller: controller.scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(
                      left: 8.0,
                      right: 8.0,
                      top: 8.0,
                      bottom: 80.0),
                  itemCount: deliveryNoteItems.length,
                  itemBuilder: (context, index) {
                    final item = deliveryNoteItems[index];
                    if (item.name != null &&
                        !controller.itemKeys
                            .containsKey(item.name)) {
                      controller.itemKeys[item.name!] = GlobalKey();
                    }
                    final isHighlighted =
                        controller.recentlyAddedItemCode.value ==
                            item.itemCode;

                    return Dismissible(
                      key: ValueKey(item.name ?? index),
                      direction: isEditable
                          ? DismissDirection.endToStart
                          : DismissDirection.none,
                      confirmDismiss: (_) async {
                        if (isEditable) {
                          await controller
                              .deleteItem(item);
                        }
                        return false;
                      },
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: cs.errorContainer,
                        child: Icon(Icons.delete_outline,
                            color: cs.onErrorContainer, size: 28),
                      ),
                      child: Obx(() => DocItemCard(
                        key:  controller.itemKeys[item.name],
                        data: ItemCardData.fromDeliveryNoteItem(
                          item,
                          isEditable:    isEditable,
                          isHighlighted: isHighlighted,
                          showPacking:   controller
                                  .deliveryNote.value?.isReturn != true,
                        ),
                        onTap: isEditable
                            ? () => controller.editItem(item)
                            : null,
                        onEdit: isEditable
                            ? () => controller.editItem(item)
                            : null,
                        isLoadingEdit:
                            controller.loadingForItemName.value ==
                                item.name,
                        onDelete: isEditable
                            ? () => controller
                                .deleteItem(item)
                            : null,
                      )),
                    );
                  },
                ));
              }

              // ── POS-grouped list ──────────────────────────────────────
              final posItems       = posUpload.items;
              final groupedDnItems = controller.groupedItems;
              final dnQtyByLine    = controller.dnQtyByLine;
              final overview       = controller.packing;
              final progress       = controller.showsPacking
                  ? controller.lineOverview
                  : null;
              final noteDocstatus  =
                  controller.deliveryNote.value?.docstatus ?? 0;
              // "No Packing Slips" above the list says it for every line.
              final packing =
                  overview == null || overview.hasNoSlips ? null : overview;

              final completed      = controller.completedLines;

              final filteredItems = posItems.where((posItem) {
                if (controller.itemFilter.value == 'Completed') {
                  return completed.contains(posItem.idx);
                } else if (controller.itemFilter.value == 'Pending') {
                  return !completed.contains(posItem.idx);
                }
                return true;
              }).toList();

              if (filteredItems.isEmpty) {
                return _emptyList(context, 'No items match the filter.');
              }

              return _pullToRefresh(context, ListView.builder(
                controller: controller.scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                    left: 8.0,
                    right: 8.0,
                    top: 8.0,
                    bottom: 80.0),
                itemCount: filteredItems.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _buildOverview(context);
                  final posItem      = filteredItems[index - 1];
                  final serialNumber = posItem.idx.toString();
                  final dnItemsForThisPosItem =
                      groupedDnItems[serialNumber] ?? [];
                  final expansionKey = '${posItem.idx}';

                  if (!controller.itemKeys
                      .containsKey(expansionKey)) {
                    controller.itemKeys[expansionKey] = GlobalKey();
                  }

                  final line = progress?.lines[posItem.idx];
                  final buckleWarning = strapBuckleWarning(
                      dnItemsForThisPosItem, serialNumber);

                  return Container(
                    key: controller.itemKeys[expansionKey],
                    child: ItemGroupCard(
                      isExpanded:      currentExpandedKey == expansionKey,
                      serialNo:        posItem.idx,
                      itemName:        posItem.itemName,
                      rate:            posItem.rate,
                      totalQty:        posItem.quantity,
                      scannedQty:      dnQtyByLine[posItem.idx] ?? 0,
                      currency:        currency,
                      totalQtyLabel:   'POS Qty',
                      scannedQtyLabel: 'DN Qty',
                      unit:            posItem.quantityUnit,
                      rateUnit:        posItem.rateUnit,
                      progress: progress == null || line == null
                          ? null
                          : LineProgressBars(
                              line:          line,
                              overview:      progress,
                              noteDocstatus: noteDocstatus,
                              showPacking:   overview != null,
                              onSlipsTap:    controller.openPackingSlips,
                            ),
                      // A submitted note can no longer be put right.
                      warning: isEditable ? buckleWarning : null,
                      openStatus:
                          buckleWarning == null ? null : 'Check Buckles',
                      onToggle: () =>
                          controller.toggleInvoiceExpand(expansionKey),
                      children: dnItemsForThisPosItem
                          .asMap()
                          .entries
                          .map((entry) {
                        final groupIndex = entry.key;
                        final item       = entry.value;
                        if (item.name != null &&
                            !controller.itemKeys
                                .containsKey(item.name)) {
                          controller.itemKeys[item.name!] =
                              GlobalKey();
                        }
                        final isHighlighted =
                            controller.recentlyAddedItemCode.value ==
                                item.itemCode;

                        return Obx(() => DocItemCard(
                          key:  controller.itemKeys[item.name],
                          data: ItemCardData.fromDeliveryNoteItem(
                            item,
                            index:         groupIndex,
                            isEditable:    isEditable,
                            isHighlighted: isHighlighted,
                            showPacking:   packing != null,
                            packing:       packing?.ofRow(item),
                          ),
                          onTap: isEditable
                              ? () => controller.editItem(item)
                              : null,
                          onEdit: isEditable
                              ? () => controller.editItem(item)
                              : null,
                          isLoadingEdit:
                              controller.loadingForItemName.value ==
                                  item.name,
                          onDelete: isEditable
                              ? () => controller
                                  .deleteItem(item)
                              : null,
                        ));
                      }).toList(),
                    ),
                  );
                },
              ));
            }),
          ),

          // ── Scanner ───────────────────────────────────────────────────────
          Obx(() {
            if (controller.deliveryNote.value?.docstatus != 0) {
              return const SizedBox.shrink();
            }
            if (controller.isItemSheetOpen.value ||
                controller.isLoadingItemEdit.value) {
              return const SizedBox.shrink();
            }

            if (controller.isScanning.value ||
                controller.isAddingItem.value) {
              return BarcodeInputWidget(
                onScan:      (code) {},
                isLoading:   controller.isScanning.value,
                isSuccess:   controller.isAddingItem.value,
                controller:  controller.barcodeController,
                activeRoute: AppRoutes.DELIVERY_NOTE_FORM,
                avoidSideInsets: true,
              );
            }
            return BarcodeInputWidget(
              onScan:      (code) => controller.scanBarcode(code),
              controller:  controller.barcodeController,
              activeRoute: AppRoutes.DELIVERY_NOTE_FORM,
              avoidSideInsets: true,
            );
          }),
          SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
        ],
      );
    });
  }

  // ── Sales Order lines ─────────────────────────────────────────────────────────

  /// One card per open SO line (ordered vs picked), with the DN rows picked
  /// against it nested inside — the POS-grouped layout keyed by `so_detail`.
  Widget _buildSoLineList(
    BuildContext context,
    SoPickContext so,
    List<DeliveryNoteItem> rows,
    bool isEditable,
    String? currency,
  ) {
    final filter = controller.itemFilter.value;
    // Read here, not in itemBuilder: the builder runs at layout time,
    // outside the enclosing Obx, so a read there would not rebuild on toggle.
    final expandedKey = controller.expandedInvoice.value;
    final lines = so.lines.where((l) {
      // Hide lines already delivered in full — unless this DN has rows on them.
      if (l.pendingQty <= 0 && !rows.any((r) => r.soDetail == l.soDetail)) {
        return false;
      }
      final picked = SoPick.pickedQty(l.soDetail, rows);
      if (filter == 'Completed') return picked >= l.pendingQty;
      if (filter == 'Pending') return picked < l.pendingQty;
      return true;
    }).toList();

    final overview = controller.packing;
    final showPacking = overview == null
        ? controller.deliveryNote.value?.isReturn != true
        : !overview.hasNoSlips;

    // Rows not tied to any line of this order (e.g. added in desk) stay
    // visible and editable rather than silently disappearing.
    final details = so.lines.map((l) => l.soDetail).toSet();
    final orphans = filter == 'All'
        ? rows.where((r) => !details.contains(r.soDetail)).toList()
        : const <DeliveryNoteItem>[];

    if (lines.isEmpty && orphans.isEmpty) {
      return _emptyList(
        context,
        filter == 'All'
            ? 'Nothing left to deliver on ${so.name}.'
            : 'No items match the filter.',
      );
    }

    return _pullToRefresh(context, ListView.builder(
      controller: controller.scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(left: 8, right: 8, top: 4, bottom: 80),
      itemCount: lines.length + orphans.length + 1,
      itemBuilder: (context, position) {
        if (position == 0) return _buildOverview(context);
        final index = position - 1;
        if (index >= lines.length) {
          final item = orphans[index - lines.length];
          return Obx(() => DocItemCard(
                data: ItemCardData.fromDeliveryNoteItem(item,
                    isEditable:  isEditable,
                    showPacking: showPacking,
                    packing:     overview?.ofRow(item)),
                onTap:  isEditable ? () => controller.editItem(item) : null,
                onEdit: isEditable ? () => controller.editItem(item) : null,
                isLoadingEdit: controller.loadingForItemName.value == item.name,
                onDelete: isEditable ? () => controller.deleteItem(item) : null,
              ));
        }
        final line = lines[index];
        final key = 'so:${line.soDetail}';
        controller.itemKeys.putIfAbsent(key, () => GlobalKey());
        final lineRows =
            rows.where((r) => r.soDetail == line.soDetail).toList();
        final picked = SoPick.pickedQty(line.soDetail, rows);

        return Container(
          key: controller.itemKeys[key],
          child: ItemGroupCard(
            isExpanded:      expandedKey == key,
            serialNo:        line.idx,
            itemName:        '${line.itemCode} · ${line.itemName}',
            rate:            line.rate,
            totalQty:        line.pendingQty,
            scannedQty:      picked,
            remainingQty:    (line.pendingQty - picked).clamp(0.0, line.pendingQty),
            currency:        currency,
            totalQtyLabel:   'To deliver',
            scannedQtyLabel: 'Picked',
            unit:            (line.uom ?? 'pcs').toLowerCase(),
            onToggle: () => controller.toggleInvoiceExpand(key),
            children: lineRows.asMap().entries.map((entry) {
              final item = entry.value;
              if (item.name != null) {
                controller.itemKeys.putIfAbsent(item.name!, () => GlobalKey());
              }
              return Obx(() => DocItemCard(
                    key:  item.name == null ? null : controller.itemKeys[item.name],
                    data: ItemCardData.fromDeliveryNoteItem(
                      item,
                      index:         entry.key,
                      isEditable:    isEditable,
                      showPacking:   showPacking,
                      packing:       overview?.ofRow(item),
                      isHighlighted:
                          controller.recentlyAddedItemCode.value == item.itemCode,
                    ),
                    onTap:  isEditable ? () => controller.editItem(item) : null,
                    onEdit: isEditable ? () => controller.editItem(item) : null,
                    isLoadingEdit:
                        controller.loadingForItemName.value == item.name,
                    onDelete: isEditable ? () => controller.deleteItem(item) : null,
                  ));
            }).toList(),
          ),
        );
      },
    ));
  }

  /// How far the order and its packing are. The first row of the list, so that
  /// it scrolls away and leaves the screen to the lines.
  Widget _buildOverview(BuildContext context) => Obx(() {
        final progress = controller.orderProgress;
        final packing = controller.packing;
        final showPacking =
            packing != null || controller.packingSlips.isLoading.value;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            children: [
              if (progress != null) ...[
                OrderProgressCard(
                  progress: progress,
                  wide: OrderStepper.isWide(context),
                ),
                const SizedBox(height: 8),
              ],
              if (showPacking) ...[
                PackingSummaryBanner(
                  packing: packing,
                  failed: controller.packingSlips.rows.value?.failed ?? false,
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        );
      });

  Widget _emptyList(BuildContext context, String text) =>
      _pullToRefresh(context, ListView(
        controller: controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8, bottom: 80),
        children: [
          _buildOverview(context),
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.scheme.textMuted),
            ),
          ),
        ],
      ));

  Widget _pullToRefresh(BuildContext context, Widget list) => Padding(
        padding: sideInsets(context),
        child: RefreshIndicator(
          onRefresh: controller.refreshFromPull,
          child: list,
        ),
      );

  // ── Shared helpers ────────────────────────────────────────────────────────────

  // These thin adapters forward to the shared global widgets so the markup
  // lives in one canonical place; only the controller wiring stays local.

  Widget _buildSectionCard({
    required BuildContext context,
    required String title,
    required List<Widget> children,
  }) =>
      DocSectionCard(
        title: title,
        margin: EdgeInsets.zero,
        children: children,
      );

  Widget _buildSummaryRow(BuildContext context, String label, String value,
          {bool isBold = false}) =>
      DocSummaryRow(label: label, value: value, isBold: isBold);

  Widget _buildFilterChip(String label, int count) => SelectableFilterChip(
        label: label,
        count: count,
        selected: controller.itemFilter.value == label,
        onSelected: (selected) {
          if (selected) controller.setFilter(label);
        },
      );
}
