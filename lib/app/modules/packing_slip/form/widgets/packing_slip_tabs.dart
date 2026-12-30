import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/barcode_input_widget.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/global_widgets/shake_on_trigger.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dn_link_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dock.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_more_menu.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_note_state.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_other_slips_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_total_qty_bar.dart';
import 'package:multimax/app/shared/pos_upload/item_group_card.dart';

/// The form as it was before 2.95.0: Details and Items in tabs, Save in the
/// header, and the Delivery Note's items in cards that open one at a time.
class PackingSlipTabs extends StatefulWidget {
  const PackingSlipTabs({super.key});

  @override
  State<PackingSlipTabs> createState() => _PackingSlipTabsState();
}

class _PackingSlipTabsState extends State<PackingSlipTabs> {
  final controller = Get.find<PackingSlipFormController>();

  /// The invoice serial whose card is open. Kept here so that it survives a
  /// look at the other tab.
  final _open = ''.obs;

  @override
  Widget build(BuildContext context) => Obx(() {
    final slip = controller.packingSlip.value;
    final unsaved = controller.isDirty.value && controller.hasUnsavedRows;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: NestedScrollView(
          headerSliverBuilder: (_, _) => [
            DocTypeFormHeader(
              title: slip?.name ?? 'Packing Slip',
              docType: 'Packing Slip',
              avoidSideInsets: true,
              collapseWhenShort: true,
              statusLabel: slip?.status,
              docStatus: slip?.docstatus ?? 0,
              canSave: unsaved && controller.switchingTo.value == null,
              isSaving: controller.isSaving.value,
              saveResult: controller.saveResult.value,
              onSave: slip?.docstatus == 0 ? controller.saveDocument : null,
              onReload: controller.mode != 'new' && !controller.isDirty.value
                  ? controller.reloadDocument
                  : null,
              extraActions: [
                RealtimeSyncStatusIcon(
                  isConnected: controller.isRealtimeConnected,
                  isSyncing: controller.isRemoteSyncing,
                ),
                const PackingSlipMoreMenu(inTabs: true),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Details'),
                  Tab(text: 'Items'),
                ],
              ),
            ),
          ],
          body: controller.isLoading.value
              ? const Center(child: CircularProgressIndicator())
              : slip == null
              ? FormEmptyState(
                  icon: Icons.error_outline,
                  message: 'This Packing Slip could not be opened.',
                  action: FilledButton.icon(
                    onPressed: controller.fetchDocument,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry'),
                  ),
                )
              : TabBarView(
                  children: [
                    _Details(slip),
                    _Items(slip, open: _open),
                  ],
                ),
        ),
      ),
    );
  });
}

class _Details extends StatelessWidget {
  const _Details(this.slip);

  final PackingSlip slip;

  Widget _field(String label, String? value, [IconData? icon]) => TextFormField(
    // Another case opens in the same form.
    key: ValueKey('$label $value'),
    initialValue: value ?? '',
    readOnly: true,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      prefixIcon: icon == null ? null : Icon(icon),
    ),
  );

  Widget _section(String title, List<Widget> children) => DocSectionCard(
    title: title,
    margin: const EdgeInsets.only(bottom: AppSpace.s4),
    children: children,
  );

  @override
  Widget build(BuildContext context) => Scrollbar(
    child: SingleChildScrollView(
      padding:
          const EdgeInsets.all(AppSpace.s3) +
          sideInsets(context) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: Column(
        children: [
          _section('General Information', [
            if (slip.name != 'New Packing Slip') ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slip.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusPill(status: slip.status),
                ],
              ),
              const Divider(height: 24),
            ],
            _field('Customer', slip.customer, Icons.person_outline),
          ]),
          _section('Package Details', [
            Row(
              children: [
                Expanded(
                  child: _field('From Case No', slip.fromCaseNo?.toString()),
                ),
                const SizedBox(width: AppSpace.s4),
                Expanded(
                  child: _field('To Case No', slip.toCaseNo?.toString()),
                ),
              ],
            ),
          ]),
          _section('References', [
            _field(
              'Delivery Note',
              slip.deliveryNote,
              Icons.description_outlined,
            ),
            const SizedBox(height: AppSpace.s4),
            _field('PO Number', slip.customPoNo, Icons.receipt_long),
          ]),
        ],
      ),
    ),
  );
}

class _Items extends GetView<PackingSlipFormController> {
  const _Items(this.slip, {required this.open});

  final PackingSlip slip;
  final RxString open;

  @override
  Widget build(BuildContext context) {
    // A phone on its side has room for the list or for what is above it.
    final sideways = MediaQuery.orientationOf(context) == Orientation.landscape;
    const above = [
      _Filters(),
      Divider(height: 1),
      PackingSlipOtherSlipsBanner(),
      PackingSlipDnLinkBanner(),
    ];
    return Column(
      children: [
        if (!sideways) ...above,
        Expanded(
          child: Padding(
            padding: sideInsets(context),
            child: Obx(() {
              final serials = controller.visibleGroupKeys;
              final hasNote = controller.linkedDeliveryNote.value != null;
              return Scrollbar(
                child: ListView(
                  padding: const EdgeInsets.all(AppSpace.s2),
                  children: [
                    if (sideways) ...above,
                    const PackingSlipNoteState(),
                    if (hasNote && serials.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(AppSpace.s6),
                        child: Center(child: Text('No items to display.')),
                      ),
                    for (final serial in serials)
                      _Group(serial, key: ValueKey(serial), open: open),
                    const ListEndFooter(hasMore: false, label: 'End of list'),
                  ],
                ),
              );
            }),
          ),
        ),
        if (sideways)
          const PackingSlipDock(withSave: false)
        else ...[
          PackingSlipTotalQtyBar(slip: slip),
          if (slip.docstatus == 0) const _ScanField(),
          SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
        ],
      ],
    );
  }
}

class _ScanField extends GetView<PackingSlipFormController> {
  const _ScanField();

  @override
  Widget build(BuildContext context) => Obx(() {
    if (controller.isItemSheetOpen.value) return const SizedBox.shrink();
    return ShakeOnTrigger(
      trigger: controller.shakeTrigger.value,
      child: BarcodeInputWidget(
        onScan: controller.scanBarcode,
        isLoading:
            controller.isScanning.value || controller.switchingTo.value != null,
        hintText: 'Scan Item / Batch',
        controller: controller.barcodeController,
        activeRoute: AppRoutes.PACKING_SLIP_FORM,
      ),
    );
  });
}

class _Filters extends GetView<PackingSlipFormController> {
  const _Filters();

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s4,
        vertical: AppSpace.s2,
      ),
      child: Obx(
        () => Row(
          children: [
            for (final (label, count) in [
              ('All', controller.allCount),
              ('Pending', controller.pendingCount),
              ('Completed', controller.completedCount),
            ])
              Padding(
                padding: const EdgeInsets.only(right: AppSpace.s2),
                child: SelectableFilterChip(
                  label: label,
                  count: count,
                  selected: controller.shownFilter == label,
                  onSelected: (selected) {
                    if (selected) controller.setFilter(label);
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The rows of one invoice serial, in a card that opens.
class _Group extends GetView<PackingSlipFormController> {
  const _Group(this.serial, {super.key, required this.open});

  final String serial;
  final RxString open;

  @override
  Widget build(BuildContext context) => Obx(() {
    final rows = controller.getDnItemsForSerial(serial);
    final posName = controller.getPosItemName(serial);
    return ItemGroupCard(
      isExpanded: open.value == serial,
      serialNo: int.tryParse(serial) ?? 0,
      itemName: posName.isNotEmpty
          ? posName
          : rows.firstOrNull?.itemName ?? 'Unknown Item',
      rate: 0,
      posUploadQty: controller.getPosUploadQtyForSerial(serial),
      posUploadQtyLabel: 'POS Qty',
      totalQty: controller.getTotalDnQtyForSerial(serial),
      totalQtyLabel: 'DN Qty',
      scannedQty: controller.getGlobalPackedQty(serial),
      scannedQtyLabel: 'PS Qty',
      unit: controller.getUomForSerial(serial),
      onToggle: () => open.value = open.value == serial ? '' : serial,
      children: [for (final row in rows) _Row(row)],
    );
  });
}

class _Row extends GetView<PackingSlipFormController> {
  const _Row(this.row);

  final DeliveryNoteItem row;

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall?.copyWith(color: scheme.textMuted);
    final packed = controller.getPackedQtyForDnItem(row.name);
    final done = packed >= row.qty;
    final (tint, ink) = done
        ? (AppColors.green500.withValues(alpha: 0.13), doneInk(context))
        : packed > 0
        ? (AppColors.orange500.withValues(alpha: 0.13), warnInk(context))
        : (scheme.subtle, scheme.textMuted);
    return PackingRowShell(
      dnDetail: row.name,
      item: controller.getCurrentSlipItem(row.name),
      onTap: () => controller.packRow(row),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s4,
          vertical: AppSpace.s3,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.s2),
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: Icon(
                done ? Icons.check : Icons.inventory_2_outlined,
                size: 16,
                color: ink,
              ),
            ),
            const SizedBox(width: AppSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.itemCode,
                    style: text.titleSmall?.copyWith(color: scheme.text),
                  ),
                  if ((row.itemName ?? '').isNotEmpty)
                    Text(
                      row.itemName!,
                      style: small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if ((row.idx ?? 0) > 0)
                    Text(
                      'Row #${row.idx}',
                      style: small?.copyWith(
                        color: statusInk(
                          context,
                          light: AppColors.blue700,
                          dark: AppColors.blue300,
                        ),
                      ),
                    ),
                  if ((row.batchNo ?? '').isNotEmpty)
                    Text('Batch: ${row.batchNo}', style: small),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${packQty(packed)} / ${packQty(row.qty)}',
                  style: text.titleSmall?.copyWith(
                    color: done ? ink : scheme.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if ((row.uom ?? '').isNotEmpty) Text(row.uom!, style: small),
              ],
            ),
            if (controller.isDraft)
              Padding(
                padding: const EdgeInsets.only(left: AppSpace.s2),
                child: Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: scheme.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  });
}
