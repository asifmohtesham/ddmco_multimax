import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:share_plus/share_plus.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/document_print_button.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_sheet.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_customer_note.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';
import 'package:multimax/app/modules/global_widgets/workflow_action_sheet.dart';
import 'package:multimax/app/modules/pos_upload/widgets/pos_upload_timeline.dart';
import 'package:multimax/app/shared/pos_upload/packing_widgets.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';

class PosUploadFormScreen extends GetView<PosUploadFormController> {
  const PosUploadFormScreen({super.key});

  static const _tabs = TabBar(
    tabs: [
      Tab(text: 'Details'),
      Tab(text: 'Items'),
    ],
  );
  static const _deliveryActionsHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    // Single outer Obx drives the AppBar title reactively (fix #5).
    return Obx(() {
      final title = controller.posUpload.value?.name.isNotEmpty == true
          ? controller.posUpload.value!.name
          : controller.name.isNotEmpty
          ? controller.name
          : 'POS Upload';
      final isLoading = controller.isLoading.value;
      final posUpload = controller.posUpload.value;
      final hasDeliveryActions = controller.deliveryActions.isNotEmpty;
      // Gate on the loaded DN object (not linkedDocName): if the DN detail
      // fetch failed, deliveryNote stays null and the export stays disabled
      // instead of throwing when the sheet opens.
      final canShare =
          controller.deliveryNote.value != null ||
          controller.packingSlips.isNotEmpty;

      return DefaultTabController(
        length: 2,
        child: Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (ctx, _) => [
              DocTypeFormHeader(
                title: title,
                docType: 'POS Upload',
                statusLabel: posUpload?.status,
                onShare: canShare ? () => _showShareSheet(context) : null,
                extraActions: [
                  Obx(() {
                    if (!controller.deliveryActionDiscoveryFailed.value) {
                      return const SizedBox.shrink();
                    }
                    return AsyncIconButton(
                      busy: controller.deliveryActionBusy,
                      showSpinnerWhenBusy: () =>
                          controller.isRetryingDeliveryActions,
                      onPressed: controller.retryDeliveryActions,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Retry delivery actions',
                    );
                  }),
                  Obx(
                    () => DocumentPrintButton(
                      doctype: 'POS Upload',
                      name: controller.posUpload.value?.name,
                      isDirty: controller.isDirty,
                    ),
                  ),
                  RealtimeSyncStatusIcon(
                    isConnected: controller.isRealtimeConnected,
                    isSyncing: controller.isRemoteSyncing,
                  ),
                  ReportFieldsAction(
                    controller: controller.itemFields,
                    layout: controller.itemLayout,
                  ),
                ],
                bottom: hasDeliveryActions
                    ? PreferredSize(
                        preferredSize: Size.fromHeight(
                          _tabs.preferredSize.height + _deliveryActionsHeight,
                        ),
                        child: Column(
                          children: [_buildDeliveryActions(context), _tabs],
                        ),
                      )
                    : _tabs,
              ),
            ],
            body: isLoading
                ? const Center(child: CircularProgressIndicator())
                : posUpload == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'POS Upload not found.',
                          style: TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  )
                : TabBarView(
                    children: [
                      _DetailsTab(controller: controller),
                      _ItemsTab(controller: controller),
                    ],
                  ),
          ),
        ),
      );
    });
  }

  Widget _buildDeliveryActions(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final route = ModalRoute.of(context);
    final style = FilledButton.styleFrom(
      backgroundColor: colors.onPrimary,
      foregroundColor: colors.primary,
      disabledBackgroundColor: colors.primary,
      disabledForegroundColor: colors.onPrimary,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    );
    return SizedBox(
      height: _deliveryActionsHeight,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Obx(
            () => Row(
              children: [
                for (final action in controller.deliveryActions)
                  Padding(
                    key: ValueKey(action),
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: AsyncFilledButton(
                      busy: controller.deliveryActionBusy,
                      showSpinnerWhenBusy: () =>
                          controller.isApplyingDeliveryAction(action),
                      label: action.label,
                      icon: Icon(workflowActionIcon(action.icon), size: 18),
                      style: style,
                      spinnerColor: colors.onPrimary,
                      onPressed: () => controller.runDeliveryAction(
                        action,
                        (options) => showWorkflowActionSheet(
                          context,
                          action,
                          options: options,
                        ),
                        isFormCurrent: () =>
                            context.mounted && (route?.isCurrent ?? true),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Must match the column names in the controller's export builders
  // (_buildPackingSlipExcel / buildDeliveryNoteExcelBytes).
  static List<String> _columnNames(ExportDocType docType, bool compact) {
    // Ref Code resolves from the POS Upload items by invoice serial.
    final base = compact
        ? [
            'Invoice Serial #',
            'Ref Code',
            'Item Name',
            'Qty',
            'Country of Origin',
          ]
        : [
            'Invoice Serial #',
            'Ref Code',
            'Variant Of',
            'Item Code',
            'Item Name',
            'Qty',
            'Country of Origin',
          ];
    return docType == ExportDocType.packingSlip ? ['Case #', ...base] : base;
  }

  static const _shortLabels = {
    'Case #': 'Case',
    'Invoice Serial #': 'Serial',
    'Ref Code': 'Ref',
    'Variant Of': 'Variant',
    'Item Code': 'Code',
    'Item Name': 'Item',
    'Qty': 'Qty',
    'Country of Origin': 'Country',
  };

  void _showShareSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final hasDn = controller.deliveryNote.value != null;
        final hasPs = controller.packingSlips.isNotEmpty;
        // Default to the most-used export when available.
        var docType = hasPs
            ? ExportDocType.packingSlip
            : ExportDocType.deliveryNote;
        var compact = true;
        String? sortByColumn;
        var isExporting = false;
        return StatefulBuilder(
          builder: (ctx, setState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Export as Excel',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ExportDocType>(
                    segments: [
                      ButtonSegment(
                        value: ExportDocType.deliveryNote,
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: const Text('Delivery Note'),
                        enabled: hasDn,
                      ),
                      ButtonSegment(
                        value: ExportDocType.packingSlip,
                        icon: const Icon(Icons.inventory_outlined),
                        label: const Text('Packing Slip'),
                        enabled: hasPs,
                      ),
                    ],
                    selected: {docType},
                    onSelectionChanged: isExporting
                        ? null
                        : (selection) => setState(() {
                            docType = selection.first;
                            // Reset sort only if the column doesn't exist
                            // for the new doc type (Case # is PS-only).
                            if (sortByColumn != null &&
                                !_columnNames(
                                  docType,
                                  compact,
                                ).contains(sortByColumn)) {
                              sortByColumn = null;
                            }
                          }),
                  ),
                  if (!hasPs || !hasDn) ...[
                    const SizedBox(height: 6),
                    Text(
                      !hasPs
                          ? 'No packing slips yet'
                          : 'Delivery note not available',
                      style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SwitchListTile(
                    title: const Text('Compact'),
                    subtitle: Text(
                      _columnNames(
                        docType,
                        compact,
                      ).map((c) => _shortLabels[c]!).join(' · '),
                    ),
                    value: compact,
                    onChanged: isExporting
                        ? null
                        : (v) => setState(() {
                            compact = v;
                            sortByColumn = null;
                          }),
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    // ignore: deprecated_member_use
                    value: sortByColumn,
                    decoration: const InputDecoration(
                      labelText: 'Sort by',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('None (natural order)'),
                      ),
                      ..._columnNames(docType, compact).map(
                        (name) =>
                            DropdownMenuItem(value: name, child: Text(name)),
                      ),
                    ],
                    onChanged: isExporting
                        ? null
                        : (v) => setState(() => sortByColumn = v),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: isExporting
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(ctx).colorScheme.onPrimary,
                            ),
                          )
                        : const Icon(Icons.table_view_outlined),
                    label: Text(isExporting ? 'Exporting…' : 'Share as Excel'),
                    onPressed: isExporting
                        ? () {}
                        : () async {
                            setState(() => isExporting = true);
                            final docLabel =
                                docType == ExportDocType.packingSlip
                                ? 'Packing Slip'
                                : 'Delivery Note';
                            try {
                              final filePath =
                                  docType == ExportDocType.packingSlip
                                  ? await controller.buildPackingSlipExcel(
                                      compact: compact,
                                      sortByColumn: sortByColumn,
                                    )
                                  : await controller.buildDeliveryNoteExcel(
                                      compact: compact,
                                      sortByColumn: sortByColumn,
                                    );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              await Share.shareXFiles(
                                [
                                  XFile(
                                    filePath,
                                    mimeType:
                                        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                                  ),
                                ],
                                subject:
                                    '${controller.posUpload.value?.name} – $docLabel',
                              );
                            } catch (e) {
                              if (ctx.mounted) {
                                setState(() => isExporting = false);
                              }
                              // GlobalSnackbar uses Get's global overlay, not
                              // ctx — safe even after the sheet was popped
                              // (e.g. Share.shareXFiles throws post-pop).
                              GlobalSnackbar.error(
                                message: 'Export failed: $e',
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Details Tab
// ─────────────────────────────────────────────────────────────────────────────

class _DetailsTab extends StatefulWidget {
  final PosUploadFormController controller;
  const _DetailsTab({required this.controller});

  @override
  State<_DetailsTab> createState() => _DetailsTabState();
}

class _DetailsTabState extends State<_DetailsTab> {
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
        linkedBanner = _StatusBanner(
          icon: Icons.sync,
          color: orangeInk,
          text: 'Fetching linked document…',
          isSpinning: true,
        );
      } else if (deliveryLink?.notice case final notice?) {
        linkedBanner = _StatusBanner(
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
        linkedBanner = _StatusBanner(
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

              _ReadOnlyField(label: 'Name', value: upload.name),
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
                _ReadOnlyField(
                  key: ValueKey('read-only-status-${upload.status}'),
                  label: 'Status',
                  value: upload.status,
                ),
              const SizedBox(height: 16),
              if (returnReason != null) ...[
                _ReadOnlyField(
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

// ─────────────────────────────────────────────────────────────────────────────
// Items Tab
// ─────────────────────────────────────────────────────────────────────────────

class _ItemsTab extends StatefulWidget {
  final PosUploadFormController controller;
  const _ItemsTab({required this.controller});

  @override
  State<_ItemsTab> createState() => _ItemsTabState();
}

class _ItemsTabState extends State<_ItemsTab> {
  // Fix #8 — own TextEditingController for the search field
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        // ── Search bar with clear button (fix #8) ───────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Obx(
            () => TextField(
              controller: _searchCtrl,
              onChanged: ctrl.filterByText,
              decoration: InputDecoration(
                labelText: 'Search Items',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: ctrl.searchQuery.value.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          ctrl.filterByText('');
                        },
                      )
                    : null,
              ),
            ),
          ),
        ),

        // ── Case filter chips (ML/KA only, fix NEW) ──────────────────────────
        Obx(() {
          final options = ctrl.caseOptions;
          if (options.isEmpty) return const SizedBox.shrink();
          final active = ctrl.activeCaseFilter.value;
          return SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: options.length + 1, // +1 for "All" chip
              separatorBuilder: (context, i) => i == 0
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 8),
                        Container(
                          width: 1,
                          height: 26,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        const SizedBox(width: 8),
                      ],
                    )
                  : const SizedBox(width: 8),
              itemBuilder: (context, i) {
                if (i == 0) {
                  // "All" chip
                  final isAll = active == null;
                  return FilterChip(
                    label: const Text('All Cases'),
                    selected: isAll,
                    onSelected: (_) => ctrl.filterByCase(null),
                    selectedColor: cs.primaryContainer,
                    checkmarkColor: cs.onPrimaryContainer,
                    labelStyle: TextStyle(
                      color: isAll
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant,
                      fontWeight: isAll ? FontWeight.w600 : FontWeight.normal,
                    ),
                  );
                }
                final opt = options[i - 1];
                final isSelected = active == opt;
                return FilterChip(
                  avatar: Icon(
                    Icons.inventory_outlined,
                    size: 14,
                    color: isSelected
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                  ),
                  label: Text(
                    '${opt.label} • ${PosUploadFormController.fmtQty(opt.totalQty)}',
                  ),
                  selected: isSelected,
                  onSelected: (_) => ctrl.filterByCase(isSelected ? null : opt),
                  selectedColor: cs.primaryContainer,
                  checkmarkColor: cs.onPrimaryContainer,
                  labelStyle: TextStyle(
                    color: isSelected
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                );
              },
            ),
          );
        }),

        // ── On the Delivery Note or not ────────────────────────────────────
        Obx(() {
          // Read before the early return, so the chips appear with the note.
          final active = ctrl.noteFilter.value;
          ctrl.packing.value;
          if (!ctrl.hasNoteSplit) return const SizedBox.shrink();
          return SizedBox(
            height: 48,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final filter in NoteLineFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(
                        '${filter.label} ${ctrl.noteFilterCount(filter)}',
                      ),
                      selected: active == filter,
                      onSelected: (_) => ctrl.filterByNote(filter),
                      selectedColor: cs.primaryContainer,
                      checkmarkColor: cs.onPrimaryContainer,
                      labelStyle: TextStyle(
                        color: active == filter
                            ? cs.onPrimaryContainer
                            : cs.onSurfaceVariant,
                        fontWeight: active == filter
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        // ── Linked-doc loading indicator ───────────────────────────────────────
        Obx(() {
          final isLoadingLinked = ctrl.isLoadingLinked.value;
          final isLoadingPS = ctrl.isLoadingPackingSlips.value;
          final linkedType = ctrl.linkedDocType.value;

          if (isLoadingLinked || isLoadingPS) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isLoadingLinked
                        ? 'Fetching ${linkedType == LinkedDocType.deliveryNote ? 'Delivery Note' : 'Stock Entry'}…'
                        : 'Fetching Packing Slips…',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
            );
          }

          return const SizedBox.shrink();
        }),

        // ── List ──────────────────────────────────────────────────────────
        Expanded(
          child: Obx(() {
            final items = ctrl.filteredItems;
            final allItems = ctrl.posUpload.value?.items ?? [];
            final hasSearch = ctrl.searchQuery.value.isNotEmpty;
            final hasCase = ctrl.activeCaseFilter.value != null;
            final packing = ctrl.packing.value;
            // The lines left out of this view, one tap away.
            final hidden =
                ctrl.noteFilter.value == NoteLineFilter.onNote &&
                    ctrl.hasNoteSplit &&
                    !hasSearch &&
                    !hasCase
                ? ctrl.noteFilterCount(NoteLineFilter.notOnNote)
                : 0;

            // Fix #7 — rich empty states
            if (items.isEmpty) {
              if (allItems.isEmpty) {
                return const _EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No items',
                  subtitle: 'This POS Upload has no line items.',
                );
              }
              if (hasCase && hasSearch) {
                return _EmptyState(
                  icon: Icons.search_off,
                  title: 'No results',
                  subtitle:
                      'No items match "${ctrl.searchQuery.value}" in ${ctrl.activeCaseFilter.value!.label}.',
                  actionLabel: 'Clear filters',
                  onAction: ctrl.clearFilters,
                );
              }
              if (hasCase) {
                return _EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'No items in ${ctrl.activeCaseFilter.value!.label}',
                  subtitle:
                      'Try selecting a different case or remove the filter.',
                  actionLabel: 'Show all',
                  onAction: () => ctrl.filterByCase(null),
                );
              }
              return _EmptyState(
                icon: Icons.search_off,
                title: 'No results',
                subtitle: 'No items match "${ctrl.searchQuery.value}".',
                actionLabel: 'Clear search',
                onAction: () {
                  _searchCtrl.clear();
                  ctrl.filterByText('');
                },
              );
            }

            return RefreshIndicator(
              // Fix #12 — pull-to-refresh
              onRefresh: ctrl.reloadDocument,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  16,
                  4,
                  16,
                  24 + MediaQuery.of(context).padding.bottom,
                ),
                itemCount: items.length + (hidden > 0 ? 2 : 1),
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  if (index == items.length && hidden > 0) {
                    return _NotOnNoteRow(
                      count: hidden,
                      onTap: () => ctrl.filterByNote(NoteLineFilter.notOnNote),
                    );
                  }
                  if (index >= items.length) {
                    return _ItemsEnd(
                      packing: packing == null || packing.hasNoSlips
                          ? null
                          : packing,
                    );
                  }
                  final item = items[index];
                  return Obx(() {
                    final allPsItems = ctrl.resolvedPsItems[item.idx] ?? [];
                    final cf = ctrl.activeCaseFilter.value;
                    final overview =
                        ctrl.packing.value ?? ctrl.lineOverview.value;
                    final line = overview?.lines[item.idx];
                    final fields = ctrl.itemFields.state.value;
                    final layout = ctrl.itemLayout.layout.value;
                    final visiblePsItems = cf == null
                        ? allPsItems
                        : allPsItems
                              .where((e) => e.psName == cf.psName)
                              .toList();
                    return _ItemCard(
                      key: ValueKey(item.idx),
                      item: item,
                      fields: fields,
                      layout: layout,
                      displayIndex: item.idx,
                      isLoadingLinked: ctrl.isLoadingLinked.value,
                      isLoadingPS: ctrl.isLoadingPackingSlips.value,
                      linkedDocType: ctrl.linkedDocType.value,
                      resolvedSerial: ctrl.resolvedSerials[item.idx],
                      progress: overview == null || line == null
                          ? null
                          : LineProgressBars(
                              line: line,
                              overview: overview,
                              noteDocstatus:
                                  ctrl.deliveryNote.value?.docstatus ?? 0,
                              showPacking: ctrl.packing.value != null,
                            ),
                      hasLinkedDoc: ctrl.resolvedSerials.isNotEmpty,
                      psItems: visiblePsItems,
                    );
                  });
                },
              ),
            );
          }),
        ),
      ],
    );
  }
}

/// The lines that are not on the Delivery Note, folded into one row.
class _NotOnNoteRow extends StatelessWidget {
  const _NotOnNoteRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      color: cs.surfaceContainerLowest,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Flexible(
                  child: StatusPill(
                    status: 'Not on the Delivery Note',
                    colorStatus: 'Disabled',
                    wrapLabel: true,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$count ${count == 1 ? 'line' : 'lines'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.scheme.textMuted,
                  ),
                ),
                const Spacer(),
                Icon(Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "End of list", with the packing totals of all lines when there are any.
class _ItemsEnd extends StatelessWidget {
  const _ItemsEnd({required this.packing});

  final PackingOverview? packing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = context.scheme.textMuted;
    final packing = this.packing;
    const qty = PackingOverview.formatQty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text('End of list', style: text.labelSmall?.copyWith(color: muted)),
          if (packing != null) ...[
            const SizedBox(height: 2),
            Text(
              [
                'DN Qty ${qty(packing.total)}',
                if (packing.slipsRead)
                  'Draft Packed Qty ${qty(packing.draft)}',
                'Packed Qty ${qty(packing.packed)}',
                if (packing.slipsRead) packing.casesCount,
              ].join(' · '),
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Item Card  — Fix #1: typed PosUploadItem, no more dynamic
// ─────────────────────────────────────────────────────────────────────────────

class _ItemCard extends StatefulWidget {
  final PosUploadItem item;
  final FieldsState fields;
  final FieldsLayout layout;
  final int displayIndex;
  final bool isLoadingLinked;
  final bool isLoadingPS;
  final LinkedDocType linkedDocType;
  final String? resolvedSerial;

  /// How far this line is; null without a Delivery Note.
  final Widget? progress;
  final bool hasLinkedDoc;
  final List<PsItemEntry> psItems;

  const _ItemCard({
    super.key,
    required this.item,
    required this.fields,
    required this.layout,
    required this.displayIndex,
    required this.isLoadingLinked,
    required this.isLoadingPS,
    required this.linkedDocType,
    required this.resolvedSerial,
    required this.progress,
    required this.hasLinkedDoc,
    required this.psItems,
  });

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(_ItemCard old) {
    super.didUpdateWidget(old);
    if (old.psItems.isNotEmpty && widget.psItems.isEmpty) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final matchStatus = _resolveMatchStatus();
    String label(String key) =>
        widget.fields.label(key) ?? posUploadItemLabels[key]!;
    String value(String key) => posUploadItemFieldValue(key, widget.item);
    // A cell with a condition shows only on rows where that field has a value.
    bool applies(String key) {
      final condition = cellOf(widget.layout, key).showWhen;
      return condition == null ||
          !posUploadItemLabels.containsKey(condition) ||
          value(condition) != '—';
    }

    // The fields nested in [key]'s cell. One without its label is left out
    // on rows where it has no value.
    List<_Nested> nested(String key) => [
      for (final entry in cellOf(widget.layout, key).nested)
        if (posUploadItemLabels.containsKey(entry.key))
          if (entry.label || value(entry.key) != '—')
            (
              key: entry.key,
              label: entry.label ? label(entry.key) : null,
              value: value(entry.key),
              style: entry.style,
            ),
    ];

    final stats = [
      for (final key in orderFields(posUploadItemStatKeys, widget.layout))
        if (widget.fields.shows(key) && applies(key)) key,
    ];
    final columns = widget.layout.columns;
    final sized =
        columns != 0 ||
        stats.any((key) => cellOf(widget.layout, key).width != 0);
    Widget stat(String key) => _Stat(
      key: ValueKey(('stat', key)),
      label: label(key),
      value: value(key),
      highlight: key == 'amount',
      colorScheme: cs,
      nested: nested(key),
      horizontal: cellOf(widget.layout, key).horizontal,
    );
    final titleCell = cellOf(widget.layout, 'item_name');
    final titleNested = nested('item_name');
    final title = Text(
      widget.item.itemName,
      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
    );

    final chips = <Widget>[];

    if (widget.resolvedSerial != null && widget.resolvedSerial!.isNotEmpty) {
      chips.add(
        _InfoChip(
          icon: Icons.tag,
          label: '#${widget.resolvedSerial!}',
          backgroundColor: cs.secondaryContainer,
          foregroundColor: cs.onSecondaryContainer,
          tooltip: 'Invoice serial: ${widget.resolvedSerial!}',
        ),
      );
    }

    if (widget.isLoadingPS &&
        widget.linkedDocType == LinkedDocType.deliveryNote) {
      chips.add(
        _InfoChip(
          icon: Icons.hourglass_top_rounded,
          label: 'PS…',
          backgroundColor: Colors.blue.withValues(alpha: 0.12),
          foregroundColor: Colors.blue.shade700,
          isSpinner: true,
        ),
      );
    }

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      color: cs.surfaceContainerLowest,
      child: InkWell(
        onTap: widget.psItems.isNotEmpty
            ? () => setState(() => _expanded = !_expanded)
            : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: cs.primaryContainer,
                    child: Text(
                      '${widget.displayIndex}',
                      style: TextStyle(
                        fontSize: 9,
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: titleNested.isEmpty
                                  ? title
                                  : _NestedLayout(
                                      horizontal: titleCell.horizontal,
                                      children: [
                                        title,
                                        for (final entry in titleNested)
                                          _NestedText(
                                            entry,
                                            owner: 'item_name',
                                          ),
                                      ],
                                    ),
                            ),
                            if (widget.psItems.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              AnimatedRotation(
                                turns: _expanded ? 0.5 : 0.0,
                                duration: const Duration(milliseconds: 200),
                                child: Icon(
                                  Icons.expand_more,
                                  size: 18,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (widget.progress case final progress?) ...[
                          const SizedBox(height: 4),
                          progress,
                        ] else if (matchStatus != null) ...[
                          // A Stock Entry's lines.
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                matchStatus.icon,
                                size: 12,
                                color: matchStatus.color,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                matchStatus.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: matchStatus.color,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              // ── Stats: the POS Upload Item fields picked in Fields ──────
              if (stats.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Divider(height: 1),
                const SizedBox(height: 8),
                if (!sized)
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: stats.length > 1
                          ? WrapAlignment.spaceBetween
                          : WrapAlignment.start,
                      spacing: 16,
                      runSpacing: 8,
                      children: [for (final key in stats) stat(key)],
                    ),
                  )
                else
                  // Cells of a set width: the column count's equal share of
                  // the line, or the cell's own share. Long text wraps in its
                  // cell, and a cell that does not fit starts a new line.
                  LayoutBuilder(
                    builder: (context, box) {
                      const gap = 16.0;
                      final line = box.maxWidth;
                      double? width(String key) {
                        final share =
                            cellOf(widget.layout, key).fraction ??
                            (columns == 0 ? null : 1 / columns);
                        if (share == null) return null;
                        // Rounded down so shares that add up to a line fit it.
                        final exact = (line + gap) * share - gap;
                        return ((exact * 100).floor() / 100).clamp(0.0, line);
                      }

                      return SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: gap,
                          runSpacing: 8,
                          children: [
                            for (final key in stats)
                              if (width(key) case final cellWidth?)
                                SizedBox(width: cellWidth, child: stat(key))
                              else
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: line),
                                  child: stat(key),
                                ),
                          ],
                        ),
                      );
                    },
                  ),
              ],

              // ── Chips ────────────────────────────────────────────────────
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: chips),
              ],

              // ── Expanded PS items panel ─────────────────────────────────
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child: _expanded
                    ? _buildPsItemsPanel(context)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPsItemsPanel(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < widget.psItems.length; i++) ...[
            if (i > 0) const Divider(height: 16, thickness: 0.5),
            _buildPsItemRow(context, widget.psItems[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildPsItemRow(BuildContext context, PsItemEntry entry) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final psItem = entry.item;

    final caseLabel = entry.isDraft
        ? '${entry.caseLabel} · Draft'
        : entry.caseLabel;

    final subParts = <String>[psItem.itemCode];
    if (psItem.customVariantOf != null && psItem.customVariantOf!.isNotEmpty) {
      subParts.add(psItem.customVariantOf!);
    }
    if (psItem.customCountryOfOrigin != null &&
        psItem.customCountryOfOrigin!.isNotEmpty) {
      subParts.add(psItem.customCountryOfOrigin!);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Case chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            caseLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Item name + qty
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                psItem.itemName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              PosUploadFormController.fmtQty(psItem.qty),
              style: theme.textTheme.bodyMedium?.copyWith(color: cs.tertiary),
            ),
          ],
        ),
        // Subline: code · variant · country
        Text(
          subParts.join(' · '),
          style: theme.textTheme.labelSmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  _MatchStatus? _resolveMatchStatus() {
    if (!widget.hasLinkedDoc) return null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (widget.isLoadingLinked) {
      return _MatchStatus(
        icon: Icons.hourglass_top,
        label: 'Checking…',
        color: isDark ? AppColors.orange300 : AppColors.orange700,
      );
    }
    if (widget.resolvedSerial != null && widget.resolvedSerial!.isNotEmpty) {
      return _MatchStatus(
        icon: Icons.check_circle,
        label: 'Matched',
        color: isDark ? AppColors.green300 : AppColors.green700,
      );
    }
    if (widget.resolvedSerial != null) {
      return _MatchStatus(
        icon: Icons.check_circle_outline,
        label: 'Matched – no serial',
        color: isDark ? AppColors.cyan300 : AppColors.cyan700,
      );
    }
    return _MatchStatus(
      icon: Icons.cancel_outlined,
      label: 'Not found',
      color: isDark ? AppColors.red300 : AppColors.red700,
    );
  }
}

class _MatchStatus {
  final IconData icon;
  final String label;
  final Color color;
  const _MatchStatus({
    required this.icon,
    required this.label,
    required this.color,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State  (fix #7)
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 52,
              color: cs.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small reusable widgets
// ─────────────────────────────────────────────────────────────────────────────

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final String? tooltip;
  final bool isSpinner;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.tooltip,
    this.isSpinner = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget iconWidget = isSpinner
        ? SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: foregroundColor,
            ),
          )
        : Icon(icon, size: 13, color: foregroundColor);

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: chip) : chip;
  }
}

/// A field nested in another field's cell, ready to draw: its label when
/// the picker asks for one, its value and how to write it.
typedef _Nested = ({
  String key,
  String? label,
  String value,
  NestedStyle style,
});

/// A cell's own value followed by its nested fields: under it, or beside it
/// (wrapping when the line is too short).
class _NestedLayout extends StatelessWidget {
  const _NestedLayout({required this.horizontal, required this.children});

  final bool horizontal;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => horizontal
      ? Wrap(
          spacing: 8,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        );
}

class _NestedText extends StatelessWidget {
  _NestedText(this.nested, {required String owner})
    : super(key: ValueKey(('nested', owner, nested.key)));

  final _Nested nested;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final style = switch (nested.style) {
      NestedStyle.normal => theme.textTheme.bodyMedium,
      NestedStyle.secondary => theme.textTheme.bodySmall?.copyWith(
        color: cs.onSurfaceVariant,
      ),
      NestedStyle.bold => theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    };
    final label = nested.label;
    if (label == null) return Text(nested.value, style: style);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          TextSpan(text: nested.value),
        ],
      ),
      style: style,
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final ColorScheme? colorScheme;
  final List<_Nested> nested;
  final bool horizontal;
  const _Stat({
    super.key,
    required this.label,
    required this.value,
    this.highlight = false,
    this.colorScheme,
    this.nested = const [],
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme ?? Theme.of(context).colorScheme;
    final own = Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: highlight ? cs.tertiary : null,
      ),
    );
    final owner = (key as ValueKey?)?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        if (nested.isEmpty)
          own
        else
          _NestedLayout(
            horizontal: horizontal,
            children: [
              own,
              for (final entry in nested)
                _NestedText(
                  entry,
                  owner: owner is (String, String) ? owner.$2 : '',
                ),
            ],
          ),
      ],
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  final String label;
  final String value;
  const _ReadOnlyField({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      readOnly: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final bool isSpinning;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.text,
    this.isSpinning = false,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          isSpinning
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              : Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
    return onTap != null
        ? InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: content,
          )
        : content;
  }
}
