import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:multimax/app/data/mixins/dio_error_mixin.dart';
import 'package:multimax/app/data/mixins/optimistic_locking_mixin.dart';
import 'package:multimax/app/data/mixins/realtime_sync_mixin.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/stock_entry_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/delivery_note_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/data/providers/stock_entry_provider.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_controller.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/shared/pos_upload/packing_slip_loader.dart';

enum LinkedDocType { deliveryNote, stockEntry, none }

enum ExportDocType { deliveryNote, packingSlip }

/// How a slip's cases are written: "Case 2", "Cases 3–6", or the slip's name
/// when it has no case number.
String packingSlipCaseLabel(String psName, int? fromCaseNo, int? toCaseNo) {
  if (fromCaseNo == null) return psName;
  return toCaseNo == null || toCaseNo <= fromCaseNo
      ? 'Case $fromCaseNo'
      : 'Cases $fromCaseNo–$toCaseNo';
}

/// Which lines the Items tab lists, once the Delivery Note is read.
enum NoteLineFilter {
  onNote('On Delivery Note'),
  notOnNote('Not on Delivery Note'),
  all('All');

  const NoteLineFilter(this.label);
  final String label;
}

/// Represents a selectable case-range option in the case filter.
class CaseOption {
  final String psName;
  final int? fromCaseNo;
  final int? toCaseNo;
  final double totalQty;

  const CaseOption({
    required this.psName,
    this.fromCaseNo,
    this.toCaseNo,
    this.totalQty = 0,
  });

  String get label => packingSlipCaseLabel(psName, fromCaseNo, toCaseNo);

  @override
  bool operator ==(Object other) =>
      other is CaseOption && other.psName == psName;

  @override
  int get hashCode => psName.hashCode;
}

/// One Packing Slip row of a POS Upload line, for the expanded card.
class PsItemEntry {
  final String psName;
  final int? fromCaseNo;
  final int? toCaseNo;
  final bool isDraft;
  final PackingSlipItem item;
  const PsItemEntry({
    required this.psName,
    this.fromCaseNo,
    this.toCaseNo,
    this.isDraft = false,
    required this.item,
  });

  String get caseLabel => packingSlipCaseLabel(psName, fromCaseNo, toCaseNo);
}

// Stable names for the anonymous row record and column tuple used in
// sharePackingSlipExcel and _rowComparator.
typedef _PSRow = ({
  CellValue caseCell,
  String caseKey,
  int serial,
  String refCode,
  String variantOf,
  String itemCode,
  String itemName,
  double qty,
  String country,
});

typedef _PSCol = (String, CellValue Function(_PSRow));

/// Public record for a single Delivery Note export row.
/// Public (unlike _PSRow) so unit tests can call buildDnRows directly.
typedef DnRow = ({
  int serial,
  String refCode,
  String variantOf,
  String itemCode,
  String itemName,
  double qty,
  String country,
});

typedef _DnCol = (String, CellValue Function(DnRow));

// ── compute() plumbing ──────────────────────────────────────────────────────

class _PackingSlipExcelParams {
  final String docName;
  final Map<String, String> itemNameByIdx;
  final Map<String, String> refCodeByIdx;
  final List<PackingSlip> packingSlips;
  final bool compact;
  final String? sortByColumn;

  const _PackingSlipExcelParams({
    required this.docName,
    required this.itemNameByIdx,
    required this.refCodeByIdx,
    required this.packingSlips,
    required this.compact,
    this.sortByColumn,
  });
}

// Top-level function — required by compute(). Runs in a background isolate.
// Returns the final xlsx bytes (Consolas font, autofit, Excel Table injected).
List<int> _buildPackingSlipExcel(_PackingSlipExcelParams p) {
  final safeName = p.docName.replaceAll('/', '_');
  final excelFile = Excel.createExcel();
  excelFile.rename('Sheet1', safeName);
  final sheet = excelFile[safeName];

  var columns = p.compact
      ? <_PSCol>[
          ('Case #', (r) => r.caseCell),
          ('Invoice Serial #', (r) => IntCellValue(r.serial)),
          ('Ref Code', (r) => TextCellValue(r.refCode)),
          ('Item Name', (r) => TextCellValue(r.itemName)),
          ('Qty', (r) => DoubleCellValue(r.qty)),
          ('Country of Origin', (r) => TextCellValue(r.country)),
        ]
      : <_PSCol>[
          ('Case #', (r) => r.caseCell),
          ('Invoice Serial #', (r) => IntCellValue(r.serial)),
          ('Ref Code', (r) => TextCellValue(r.refCode)),
          ('Variant Of', (r) => TextCellValue(r.variantOf)),
          ('Item Code', (r) => TextCellValue(r.itemCode)),
          ('Item Name', (r) => TextCellValue(r.itemName)),
          ('Qty', (r) => DoubleCellValue(r.qty)),
          ('Country of Origin', (r) => TextCellValue(r.country)),
        ];

  final rowMap = <String, _PSRow>{};
  for (final ps in p.packingSlips) {
    final caseCell = PosUploadFormController.psCaseCell(ps);
    final caseKey = PosUploadFormController._psCaseKey(ps);
    for (final psItem in ps.items) {
      final posItemName =
          p.itemNameByIdx[psItem.customInvoiceSerialNumber] ?? psItem.itemName;
      final serial = int.tryParse(psItem.customInvoiceSerialNumber ?? '') ?? 0;
      final refCode = p.refCodeByIdx[psItem.customInvoiceSerialNumber] ?? '';
      final variantOf = psItem.customVariantOf ?? '';
      final itemCode = psItem.itemCode;
      final country = psItem.customCountryOfOrigin ?? '';

      final key = p.compact
          ? '$caseKey\x00$serial\x00$posItemName\x00$country'
          : '$caseKey\x00$serial\x00$variantOf\x00$itemCode\x00$posItemName\x00$country';

      final existing = rowMap[key];
      rowMap[key] = existing == null
          ? (
              caseCell: caseCell,
              caseKey: caseKey,
              serial: serial,
              refCode: refCode,
              variantOf: variantOf,
              itemCode: itemCode,
              itemName: posItemName,
              qty: psItem.qty,
              country: country,
            )
          : (
              caseCell: existing.caseCell,
              caseKey: existing.caseKey,
              serial: existing.serial,
              refCode: existing.refCode,
              variantOf: existing.variantOf,
              itemCode: existing.itemCode,
              itemName: existing.itemName,
              qty: existing.qty + psItem.qty,
              country: existing.country,
            );
    }
  }

  final sortedRows = rowMap.values.toList();
  if (p.sortByColumn != null) {
    final sortIdx = columns.indexWhere((c) => c.$1 == p.sortByColumn);
    if (sortIdx >= 0) {
      sortedRows.sort(
        (a, b) => PosUploadFormController._rowComparator(p.sortByColumn!, a, b),
      );
      if (sortIdx > 0) {
        final col = columns.removeAt(sortIdx);
        columns.insert(0, col);
      }
    }
  }

  // ── Document header (rows 0–3, row 3 is blank) ───────────────────────
  const tableStartRow = 4;

  CellIndex idx(int c, int r) =>
      CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);

  sheet.cell(idx(0, 0))
    ..value = TextCellValue('Packing Slip')
    ..cellStyle = CellStyle(fontFamily: 'Consolas', fontSize: 20, bold: true);

  sheet.cell(idx(0, 1))
    ..value = TextCellValue(p.docName)
    ..cellStyle = CellStyle(fontFamily: 'Consolas', fontSize: 13);

  // Export date (when the file was generated), not the document date.
  sheet.cell(idx(0, 2))
    ..value = TextCellValue(DateFormat('dd MMM yyyy').format(DateTime.now()))
    ..cellStyle = CellStyle(fontFamily: 'Consolas', fontSize: 11);

  // ── Table column headers ──────────────────────────────────────────────
  final bodyStyle = CellStyle(fontFamily: 'Consolas', fontSize: 11);

  for (int c = 0; c < columns.length; c++) {
    sheet.cell(idx(c, tableStartRow))
      ..value = TextCellValue(columns[c].$1)
      ..cellStyle = bodyStyle;
  }

  // ── Data rows ─────────────────────────────────────────────────────────
  int row = tableStartRow + 1;
  for (final r in sortedRows) {
    for (int c = 0; c < columns.length; c++) {
      sheet.cell(idx(c, row))
        ..value = columns[c].$2(r)
        ..cellStyle = bodyStyle;
    }
    row++;
  }

  // ── Totals row (rendered as the injected table's totals row) ──────────
  if (sortedRows.isNotEmpty) {
    PosUploadFormController.writeQtyTotalsRow(
      sheet: sheet,
      columnNames: columns.map((col) => col.$1).toList(),
      tableStartRow: tableStartRow,
      dataRowCount: sortedRows.length,
      style: bodyStyle,
    );
  }

  // ── Autofit ───────────────────────────────────────────────────────────
  for (int c = 0; c < columns.length; c++) {
    sheet.setColumnAutoFit(c);
  }

  final rawBytes = excelFile.encode()!;
  return PosUploadFormController._injectExcelTable(
    rawBytes,
    columns.map((col) => col.$1).toList(),
    sortedRows.length,
    tableStartRow: tableStartRow,
    sumColumnName: 'Qty',
  );
}

/// Params for the DN export isolate. Public (with the function below) so
/// unit tests can exercise the full xlsx pipeline; compute() also requires
/// a top-level or static function.
class DeliveryNoteExcelParams {
  final String docName;
  final Map<String, String> itemNameByIdx;
  final Map<String, String> refCodeByIdx;
  final List<DeliveryNoteItem> items;
  final bool compact;
  final String? sortByColumn;

  const DeliveryNoteExcelParams({
    required this.docName,
    required this.itemNameByIdx,
    this.refCodeByIdx = const {},
    required this.items,
    required this.compact,
    this.sortByColumn,
  });
}

// Top-level function — required by compute(). Runs in a background isolate.
// Mirrors _buildPackingSlipExcel: Consolas font, autofit, Excel Table injected.
List<int> buildDeliveryNoteExcelBytes(DeliveryNoteExcelParams p) {
  final safeName = p.docName.replaceAll('/', '_');
  final excelFile = Excel.createExcel();
  excelFile.rename('Sheet1', safeName);
  final sheet = excelFile[safeName];

  var columns = p.compact
      ? <_DnCol>[
          ('Invoice Serial #', (r) => IntCellValue(r.serial)),
          ('Ref Code', (r) => TextCellValue(r.refCode)),
          ('Item Name', (r) => TextCellValue(r.itemName)),
          ('Qty', (r) => DoubleCellValue(r.qty)),
          ('Country of Origin', (r) => TextCellValue(r.country)),
        ]
      : <_DnCol>[
          ('Invoice Serial #', (r) => IntCellValue(r.serial)),
          ('Ref Code', (r) => TextCellValue(r.refCode)),
          ('Variant Of', (r) => TextCellValue(r.variantOf)),
          ('Item Code', (r) => TextCellValue(r.itemCode)),
          ('Item Name', (r) => TextCellValue(r.itemName)),
          ('Qty', (r) => DoubleCellValue(r.qty)),
          ('Country of Origin', (r) => TextCellValue(r.country)),
        ];

  final sortedRows = PosUploadFormController.buildDnRows(
    items: p.items,
    itemNameByIdx: p.itemNameByIdx,
    refCodeByIdx: p.refCodeByIdx,
    compact: p.compact,
    sortByColumn: p.sortByColumn,
  );

  // Move the sorted column to the front, matching the PS export behaviour.
  if (p.sortByColumn != null) {
    final sortIdx = columns.indexWhere((c) => c.$1 == p.sortByColumn);
    if (sortIdx > 0) {
      final col = columns.removeAt(sortIdx);
      columns.insert(0, col);
    }
  }

  // ── Document header (rows 0–3, row 3 is blank) ───────────────────────
  const tableStartRow = 4;

  CellIndex idx(int c, int r) =>
      CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);

  sheet.cell(idx(0, 0))
    ..value = TextCellValue('Delivery Note')
    ..cellStyle = CellStyle(fontFamily: 'Consolas', fontSize: 20, bold: true);

  sheet.cell(idx(0, 1))
    ..value = TextCellValue(p.docName)
    ..cellStyle = CellStyle(fontFamily: 'Consolas', fontSize: 13);

  // Export date (when the file was generated), not the document date.
  sheet.cell(idx(0, 2))
    ..value = TextCellValue(DateFormat('dd MMM yyyy').format(DateTime.now()))
    ..cellStyle = CellStyle(fontFamily: 'Consolas', fontSize: 11);

  // ── Table column headers ──────────────────────────────────────────────
  final bodyStyle = CellStyle(fontFamily: 'Consolas', fontSize: 11);

  for (int c = 0; c < columns.length; c++) {
    sheet.cell(idx(c, tableStartRow))
      ..value = TextCellValue(columns[c].$1)
      ..cellStyle = bodyStyle;
  }

  // ── Data rows ─────────────────────────────────────────────────────────
  int row = tableStartRow + 1;
  for (final r in sortedRows) {
    for (int c = 0; c < columns.length; c++) {
      sheet.cell(idx(c, row))
        ..value = columns[c].$2(r)
        ..cellStyle = bodyStyle;
    }
    row++;
  }

  // ── Totals row (rendered as the injected table's totals row) ──────────
  if (sortedRows.isNotEmpty) {
    PosUploadFormController.writeQtyTotalsRow(
      sheet: sheet,
      columnNames: columns.map((col) => col.$1).toList(),
      tableStartRow: tableStartRow,
      dataRowCount: sortedRows.length,
      style: bodyStyle,
    );
  }

  // ── Autofit ───────────────────────────────────────────────────────────
  for (int c = 0; c < columns.length; c++) {
    sheet.setColumnAutoFit(c);
  }

  final rawBytes = excelFile.encode()!;
  return PosUploadFormController._injectExcelTable(
    rawBytes,
    columns.map((col) => col.$1).toList(),
    sortedRows.length,
    tableStartRow: tableStartRow,
    tableName: 'DeliveryNoteTable',
    sumColumnName: 'Qty',
  );
}

class PosUploadFormController extends GetxController
    with OptimisticLockingMixin, RealtimeSyncMixin, DioErrorMixin {
  static const manualStatusOptions = [
    'Pending',
    'In Progress',
    'Completed',
    'Cancelled',
  ];

  final PosUploadProvider _provider = Get.find<PosUploadProvider>();
  final DeliveryNoteProvider _dnProvider = Get.find<DeliveryNoteProvider>();
  final StockEntryProvider _seProvider = Get.find<StockEntryProvider>();
  final String name = Get.arguments['name'];
  final String mode = Get.arguments['mode'];

  // ── RealtimeSyncMixin requirements ─────────────────────────────────────────
  @override
  String get realtimeDoctype => 'POS Upload';
  @override
  String get realtimeDocname => name;
  @override
  var isDirty = false.obs;
  @override
  var isSaving = false.obs;

  /// Status changes commit immediately via [updateStatus]; nothing else on
  /// this screen is editable, so auto-save has nothing to do.
  @override
  Future<void> saveDocument() async {}

  // ── Core state ─────────────────────────────────────────────────────────────
  var isLoading = true.obs;
  var posUpload = Rx<PosUpload?>(null);

  final deliveryActions = <WorkflowAction>[].obs;
  final deliveryActionBusy = false.obs;
  final _deliveryActionRequest =
      Rxn<({WorkflowAction action, bool confirmed})>();
  final deliveryActionDiscoveryFailed = false.obs;

  /// Why the last delivery action was refused, shown at the top of the form
  /// until the next one or until it is dismissed.
  final deliveryActionNotice = RxnString();
  final posDeliveryDocinfo = Rxn<Map<String, dynamic>>();

  /// Whether [posDeliveryDocinfo] was asked for, also when that failed.
  final _docinfoRead = false.obs;
  final _deliveryActionsReady = false.obs;

  /// Whether [deliveryActions] are the server's for the document as shown.
  /// False while they are read again; the old ones then stay on screen,
  /// disabled, so that the form does not jump.
  bool get deliveryActionsReady => _deliveryActionsReady.value;
  int _documentGeneration = 0;

  bool _isCurrentDocument(int generation) =>
      !isClosed && generation == _documentGeneration;

  bool isApplyingDeliveryAction(WorkflowAction action) {
    final request = _deliveryActionRequest.value;
    return request?.action == action && request?.confirmed == true;
  }

  /// Server-confirmed write permission on this document (fail-closed:
  /// stays `false` until the probe succeeds).
  var canWriteStatus = false.obs;

  /// Bumped when a status update fails so the dropdown re-syncs to the
  /// authoritative server value instead of keeping the failed selection.
  var statusEditRevision = 0.obs;

  // ── Search / filter ────────────────────────────────────────────────────────
  var searchQuery = ''.obs;
  var filteredItems = <PosUploadItem>[].obs;

  /// Active case filter; null = no filter applied.
  var activeCaseFilter = Rxn<CaseOption>();

  /// Lines on the Delivery Note, the others, or all. A search looks through
  /// all of them.
  final noteFilter = NoteLineFilter.all.obs;

  /// The user picked [noteFilter]; a reload then keeps it.
  bool _noteFilterPicked = false;

  /// How many lines [filter] lists, before search and case filter.
  int noteFilterCount(NoteLineFilter filter) {
    final items = posUpload.value?.items ?? const <PosUploadItem>[];
    final lines = packing.value?.lines;
    if (lines == null || filter == NoteLineFilter.all) return items.length;
    final onNote = items.where((i) => lines[i.idx]?.onNote == true).length;
    return filter == NoteLineFilter.onNote ? onNote : items.length - onNote;
  }

  /// Whether the lines split into some on the Delivery Note and some not.
  bool get hasNoteSplit =>
      packing.value != null &&
      noteFilterCount(NoteLineFilter.onNote) > 0 &&
      noteFilterCount(NoteLineFilter.notOnNote) > 0;

  void filterByNote(NoteLineFilter filter) {
    _noteFilterPicked = true;
    noteFilter.value = filter;
    _applyFilters();
  }

  /// All distinct case options built from packingSlips (ML/KA only).
  final caseOptions = <CaseOption>[].obs;

  // ── Linked document (DN or SE) ─────────────────────────────────────────────
  var linkedDocType = LinkedDocType.none.obs;
  var linkedDocName = ''.obs;

  /// Server `creation` timestamp of the linked DN/SE — drives the timeline's
  /// relative-time for that checkpoint. Empty until the linked doc loads.
  var linkedDocCreation = ''.obs;
  var isLoadingLinked = false.obs;
  final linkedDeliveryNote = Rxn<PosUploadDeliveryNoteLink>();
  int _linkedDocumentRequest = 0;

  /// The full linked Delivery Note, retained for the DN Excel export.
  final deliveryNote = Rxn<DeliveryNote>();

  /// idx → custom_invoice_serial_number (null = no match)
  final resolvedSerials = <int, String?>{}.obs;

  // ── Packing Slip layer (ML/KA only) ────────────────────────────────────────
  final _slipLoader = PackingSlipLoader();
  late final Worker _slipWorker;

  /// True until the first answer; a later refresh keeps the figures on screen.
  RxBool get isLoadingPackingSlips => _slipLoader.isLoading;

  /// The slips could not be read, for another reason than permissions.
  bool get packingSlipsFailed => _slipLoader.rows.value?.failed ?? false;

  /// What the linked Delivery Note's slips hold, by line and in total. Null
  /// without a Delivery Note or while the slips are loading.
  final packing = Rxn<PackingOverview>();

  /// The Stock Entry of an MX-/KX- order; null when it has none.
  final _stockEntryDocstatus = RxnInt();
  final _stockEntryRead = true.obs;

  /// How far the order is, or null when no document delivers it. Read it inside
  /// an `Obx`.
  OrderProgress? get orderProgress {
    final order = posUpload.value;
    if (order == null) return null;
    final docinfo = posDeliveryDocinfo.value;
    final history = docinfo == null ? null : OrderHistory.fromDocinfo(docinfo);
    final loading = isLoadingLinked.value;
    if (OrderProgress.usesStockEntry(order.name)) {
      return OrderProgress.stockEntry(
        order: order,
        docstatus: _stockEntryDocstatus.value,
        read: _stockEntryRead.value,
        loading: loading,
        history: history,
      );
    }
    if (!OrderProgress.usesDeliveryNote(order.name)) return null;
    final note = deliveryNote.value;
    return OrderProgress.deliveryNote(
      order: order,
      note: loading
          ? const OrderNoteLoading()
          : switch (linkedDeliveryNote.value?.status) {
              PosUploadDeliveryNoteStatus.missing => null,
              PosUploadDeliveryNoteStatus.ambiguous => const OrderNoteSeveral(),
              PosUploadDeliveryNoteStatus.submitted ||
              PosUploadDeliveryNoteStatus.draft when note != null =>
                OrderDeliveryNote(name: note.name, docstatus: note.docstatus),
              _ => const OrderNoteUnread(),
            },
      overview: packing.value ?? lineOverview.value,
      packingLoading: packing.value == null,
      history: history,
      historyLoading: !_docinfoRead.value,
    );
  }

  /// [packing] without the slips: what the lines have on the Delivery Note.
  /// Already there while the slips are loading.
  final lineOverview = Rxn<PackingOverview>();

  /// The slips that count (see [PackingOverview.counted]), with their rows.
  final packingSlips = <PackingSlip>[].obs;

  /// idx → the slip rows of this POS Upload line, joined by `dn_detail`.
  final resolvedPsItems = <int, List<PsItemEntry>>{}.obs;

  // ── Number formatter ───────────────────────────────────────────────────────
  static final _numFmt = NumberFormat('#,##0.00');

  static String fmtAmount(double? v) => v == null ? '0.00' : _numFmt.format(v);

  static String fmtQty(double? v) =>
      v == null ? '0' : v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

  /// The slips in [rows] with their items. What a row is about (its POS line,
  /// variant) comes from the Delivery Note row it packs: the slip's own copies
  /// of the Invoice Serial Number and PO can be wrong or empty.
  static List<PackingSlip> buildPackingSlips({
    required List<PackingSlipRow> rows,
    required DeliveryNote note,
  }) {
    final noteRows = {for (final row in note.items) row.name: row};
    final bySlip = <String, List<PackingSlipRow>>{};
    for (final row in rows) {
      (bySlip[row.slip] ??= []).add(row);
    }
    return [
      for (final MapEntry(key: name, value: own) in bySlip.entries)
        PackingSlip(
          name: name,
          deliveryNote: note.name,
          modified: '',
          creation: own.first.creation,
          docstatus: own.first.docstatus,
          status: own.first.docstatus == 1 ? 'Submitted' : 'Draft',
          customPoNo: note.poNo,
          fromCaseNo: own.first.fromCaseNo == 0 ? null : own.first.fromCaseNo,
          toCaseNo: own.first.toCaseNo == 0 ? null : own.first.toCaseNo,
          items: [
            for (final row in own)
              PackingSlipItem(
                name: '',
                dnDetail: row.dnDetail ?? '',
                itemCode: row.itemCode,
                itemName: row.itemName,
                qty: row.qty,
                uom: noteRows[row.dnDetail]?.uom ?? '',
                batchNo: noteRows[row.dnDetail]?.batchNo ?? '',
                netWeight: 0,
                weightUom: 0,
                customInvoiceSerialNumber:
                    noteRows[row.dnDetail]?.customInvoiceSerialNumber,
                customVariantOf: noteRows[row.dnDetail]?.customVariantOf,
                itemGroup: noteRows[row.dnDetail]?.itemGroup,
                customCountryOfOrigin: row.countryOfOrigin,
              ),
          ],
        ),
    ];
  }

  // String key used for row-aggregation grouping (mirrors psCaseCell logic).
  static String _psCaseKey(PackingSlip ps) {
    if (ps.fromCaseNo == null) return ps.name;
    if (ps.toCaseNo != null && ps.toCaseNo != ps.fromCaseNo) {
      return '${ps.fromCaseNo}-${ps.toCaseNo}';
    }
    return '${ps.fromCaseNo}';
  }

  /// Returns the Excel cell value for the "Case #" column in the packing slip export.
  /// Single case → IntCellValue; range → TextCellValue("N-M"); no case → TextCellValue(ps.name).
  static CellValue psCaseCell(PackingSlip ps) {
    if (ps.fromCaseNo == null) return TextCellValue(ps.name);
    if (ps.toCaseNo != null && ps.toCaseNo != ps.fromCaseNo) {
      return TextCellValue('${ps.fromCaseNo}-${ps.toCaseNo}');
    }
    return IntCellValue(ps.fromCaseNo!);
  }

  static int _rowComparator(String col, _PSRow a, _PSRow b) {
    switch (col) {
      case 'Case #':
        final an = int.tryParse(a.caseKey.split('-').first);
        final bn = int.tryParse(b.caseKey.split('-').first);
        if (an != null && bn != null) return an.compareTo(bn);
        return a.caseKey.compareTo(b.caseKey);
      case 'Invoice Serial #':
        return a.serial.compareTo(b.serial);
      case 'Ref Code':
        return a.refCode.toLowerCase().compareTo(b.refCode.toLowerCase());
      case 'Qty':
        return a.qty.compareTo(b.qty);
      case 'Item Name':
        return a.itemName.toLowerCase().compareTo(b.itemName.toLowerCase());
      case 'Variant Of':
        return a.variantOf.toLowerCase().compareTo(b.variantOf.toLowerCase());
      case 'Item Code':
        return a.itemCode.toLowerCase().compareTo(b.itemCode.toLowerCase());
      case 'Country of Origin':
        return a.country.toLowerCase().compareTo(b.country.toLowerCase());
      default:
        return 0;
    }
  }

  /// Builds the aggregated, optionally sorted row set for the DN Excel export.
  /// Mirrors the PS export semantics: rows whose displayed text columns are
  /// identical aggregate their qty; item names resolve from the POS Upload
  /// items by invoice serial, falling back to the DN item's own name/code.
  static List<DnRow> buildDnRows({
    required List<DeliveryNoteItem> items,
    required Map<String, String> itemNameByIdx,
    Map<String, String> refCodeByIdx = const {},
    required bool compact,
    String? sortByColumn,
  }) {
    final rowMap = <String, DnRow>{};
    for (final dnItem in items) {
      final serialStr = dnItem.customInvoiceSerialNumber ?? '';
      final itemName =
          itemNameByIdx[serialStr] ?? dnItem.itemName ?? dnItem.itemCode;
      final serial = int.tryParse(serialStr) ?? 0;
      final refCode = refCodeByIdx[serialStr] ?? '';
      final variantOf = dnItem.customVariantOf ?? '';
      final itemCode = dnItem.itemCode;
      final country = dnItem.countryOfOrigin ?? '';

      final key = compact
          ? '$serial\x00$itemName\x00$country'
          : '$serial\x00$variantOf\x00$itemCode\x00$itemName\x00$country';

      final existing = rowMap[key];
      rowMap[key] = existing == null
          ? (
              serial: serial,
              refCode: refCode,
              variantOf: variantOf,
              itemCode: itemCode,
              itemName: itemName,
              qty: dnItem.qty,
              country: country,
            )
          : (
              serial: existing.serial,
              refCode: existing.refCode,
              variantOf: existing.variantOf,
              itemCode: existing.itemCode,
              itemName: existing.itemName,
              qty: existing.qty + dnItem.qty,
              country: existing.country,
            );
    }

    final rows = rowMap.values.toList();
    if (sortByColumn != null) {
      rows.sort((a, b) => _dnRowComparator(sortByColumn, a, b));
    }
    return rows;
  }

  static int _dnRowComparator(String col, DnRow a, DnRow b) {
    switch (col) {
      case 'Invoice Serial #':
        return a.serial.compareTo(b.serial);
      case 'Ref Code':
        return a.refCode.toLowerCase().compareTo(b.refCode.toLowerCase());
      case 'Qty':
        return a.qty.compareTo(b.qty);
      case 'Item Name':
        return a.itemName.toLowerCase().compareTo(b.itemName.toLowerCase());
      case 'Variant Of':
        return a.variantOf.toLowerCase().compareTo(b.variantOf.toLowerCase());
      case 'Item Code':
        return a.itemCode.toLowerCase().compareTo(b.itemCode.toLowerCase());
      case 'Country of Origin':
        return a.country.toLowerCase().compareTo(b.country.toLowerCase());
      default:
        return 0;
    }
  }

  /// Which POS Upload Item fields the item cards show; saved per site and
  /// user like the report Fields pickers.
  late final ReportFieldsController itemFields =
      ScopedReportFieldsController.forReport(posUploadItemFields);

  /// The order of those fields on a card and how many go on a line.
  late final ReportFieldsLayoutController itemLayout =
      ReportFieldsLayoutController.forReport(
        itemFields,
        defaults: posUploadItemLayout,
      );

  @override
  void onInit() {
    super.onInit();
    unawaited(itemFields.bind());
    itemLayout.bind();
    _slipWorker = ever(_slipLoader.rows, (_) => _applyPacking());
    unawaited(fetchPosUpload());
    // A state the server workflow adds takes its Desk colour on the pill.
    unawaited(_provider.loadWorkflowStates());
  }

  @override
  void onClose() {
    disposeRealtimeSync();
    _slipWorker.dispose();
    _slipLoader.dispose();
    itemLayout.dispose();
    itemFields.dispose();
    super.onClose();
  }

  // ── POS Upload ─────────────────────────────────────────────────────────────

  Future<void> fetchPosUpload() async {
    await _refreshDocument();
  }

  /// Reads the document again after it could not be shown at all.
  Future<void> retryLoad() async {
    if (isLoading.value) return;
    isLoading.value = true;
    await _refreshDocument();
  }

  Future<bool> _refreshDocument({PosUpload? savedUpload}) async {
    final generation = ++_documentGeneration;
    // An action changes the status before its history is read.
    _docinfoRead.value = false;
    _deliveryActionsReady.value = false;
    deliveryActionDiscoveryFailed.value = false;
    canWriteStatus.value = false;
    if (savedUpload != null) _showUpload(savedUpload);

    var fetched = false;
    try {
      final response = await _provider.getPosUpload(name);
      if (!_isCurrentDocument(generation)) return false;
      if (response.statusCode == 200 &&
          response.data['data'] is Map<String, dynamic>) {
        _showUpload(PosUpload.fromJson(response.data['data']));
        fetched = true;
      }
    } catch (_) {
      if (!_isCurrentDocument(generation)) return false;
    }
    if (isLoading.value) {
      isLoading.value = false;
      unawaited(initRealtimeSync());
    }
    if (!fetched && savedUpload == null) {
      isLoadingLinked.value = false;
      _docinfoRead.value = true;
      deliveryActions.clear();
      deliveryActionDiscoveryFailed.value = posUpload.value != null;
      GlobalSnackbar.error(message: 'Failed to fetch POS upload');
      return false;
    }
    isStale.value = false;
    await Future.wait([
      _discoverDeliveryActions(generation),
      _refreshDeliveryDocinfo(generation),
      fetchLinkedDocument(),
      refreshWritePermission(),
    ]);
    return _isCurrentDocument(generation);
  }

  void _showUpload(PosUpload upload) {
    posUpload.value = upload;
    _applyFilters();
  }

  Future<void> _discoverDeliveryActions(int generation) async {
    try {
      final actions = await _provider.getDeliveryActions(name);
      if (!_isCurrentDocument(generation)) return;
      // Shown exactly as the server offers them: which actions apply in which
      // state is the workflow's business, not the app's.
      deliveryActions.assignAll(actions);
      deliveryActionDiscoveryFailed.value = false;
      _deliveryActionsReady.value = true;
    } catch (_) {
      if (!_isCurrentDocument(generation)) return;
      deliveryActions.clear();
      deliveryActionDiscoveryFailed.value = true;
    }
  }

  Future<void> _refreshDeliveryDocinfo(int generation) async {
    try {
      final docinfo = await _provider.getDeliveryDocinfo(name);
      if (_isCurrentDocument(generation)) posDeliveryDocinfo.value = docinfo;
    } catch (_) {
      if (_isCurrentDocument(generation)) posDeliveryDocinfo.value = null;
    }
    if (_isCurrentDocument(generation)) _docinfoRead.value = true;
  }

  Future<void> retryDeliveryActions() async {
    if (deliveryActionBusy.value || !deliveryActionDiscoveryFailed.value)
      return;
    deliveryActionBusy.value = true;
    try {
      await _discoverDeliveryActions(_documentGeneration);
    } finally {
      deliveryActionBusy.value = false;
    }
  }

  /// Applies [action] after the user confirms it. An action with inputs
  /// first loads the choices of its Link inputs, then [collect] shows the
  /// form (or, with no inputs, a confirmation) and returns the values by
  /// fieldname, or `null` when dismissed.
  Future<void> runDeliveryAction(
    WorkflowAction action,
    Future<Map<String, String>?> Function(
      Map<String, WorkflowInputOptions> options,
    )
    collect, {
    bool Function()? isFormCurrent,
  }) async {
    final upload = posUpload.value;
    if (checkStaleAndBlock()) return;
    if (deliveryActionBusy.value ||
        isSaving.value ||
        !_deliveryActionsReady.value ||
        !deliveryActions.contains(action) ||
        upload == null ||
        upload.modified.isEmpty) {
      return;
    }

    bool isActiveForm() => !isClosed && (isFormCurrent?.call() ?? true);
    if (!isActiveForm()) return;
    final unsupported = action.unsupportedReason;
    if (unsupported != null) {
      GlobalSnackbar.warning(
        message: '${action.label} cannot be used in this app. $unsupported',
      );
      return;
    }
    deliveryActionNotice.value = null;
    _deliveryActionRequest.value = (action: action, confirmed: false);
    deliveryActionBusy.value = true;
    int? applyGeneration;
    try {
      final options = <String, WorkflowInputOptions>{};
      for (final input in action.inputs) {
        if (input.type != WorkflowInputType.link) continue;
        options[input.fieldname] = await _provider.getActionInputOptions(
          upload.name,
          action,
          input,
        );
        if (!isActiveForm()) return;
      }
      final values = await collect(options);
      if (!isActiveForm() || values == null) return;
      if (!_validActionValues(action, options, values)) return;

      // A reload while the sheet is open can leave the revision unchanged.
      // Submit the original revision and fence replies from before a later reload.
      final generation = _documentGeneration;
      applyGeneration = generation;
      _deliveryActionRequest.value = (action: action, confirmed: true);
      final saved = await _provider.applyDeliveryAction(upload, action, values);
      if (Get.isRegistered<PosUploadController>() &&
          !Get.isPrepared<PosUploadController>()) {
        unawaited(
          Get.find<PosUploadController>().refreshAfterDeliveryAction(
            upload.name,
          ),
        );
      }
      if (!_isCurrentDocument(generation) || !isActiveForm()) return;
      if (await _refreshDocument(savedUpload: saved) && isActiveForm()) {
        GlobalSnackbar.success(
          message: saved.status == action.label
              ? '${action.label} recorded'
              : '${action.label} recorded: now ${saved.status}',
        );
      }
    } catch (error) {
      if (!isActiveForm()) return;
      if (applyGeneration == null) {
        GlobalSnackbar.error(
          message: 'Unable to load the choices for ${action.label}',
        );
        return;
      }
      if (!_isCurrentDocument(applyGeneration)) return;
      await _handleDeliveryActionFailure(error, isFormCurrent);
    } finally {
      deliveryActionBusy.value = false;
      _deliveryActionRequest.value = null;
    }
  }

  /// The sheet already enforces these; this keeps a stale or misbehaving
  /// sheet from sending what the server would refuse.
  bool _validActionValues(
    WorkflowAction action,
    Map<String, WorkflowInputOptions> options,
    Map<String, String> values,
  ) {
    for (final input in action.inputs) {
      final value = values[input.fieldname]?.trim() ?? '';
      if (value.isEmpty) {
        if (input.required) return false;
        continue;
      }
      final valid = switch (input.type) {
        WorkflowInputType.select => input.options.any((o) => o.value == value),
        WorkflowInputType.link =>
          options[input.fieldname]?.contains(value) ?? false,
        WorkflowInputType.data || WorkflowInputType.smallText =>
          input.maxLength == null || value.length <= input.maxLength!,
      };
      if (!valid) return false;
    }
    return true;
  }

  Future<void> _handleDeliveryActionFailure(
    Object error,
    bool Function()? isFormCurrent,
  ) async {
    final response = error is DioException ? error.response : null;
    final status = response?.statusCode;
    final message = error is DioException
        ? _deliveryServerMessage(error)
        : null;
    final changed = message?.contains('This POS Upload changed.') == true;
    final deadlock =
        response?.data.toString().contains('QueryDeadlockError') == true;
    if (changed || deadlock || status == null || status >= 500) {
      final refreshGeneration = _documentGeneration + 1;
      await _refreshDocument();
      if (!_isCurrentDocument(refreshGeneration) ||
          !(isFormCurrent?.call() ?? true)) {
        return;
      }
      if (changed || deadlock) {
        deliveryActionNotice.value = changed
            ? '$message Try again.'
            : 'The POS Upload was being updated. Try the action again.';
      } else {
        deliveryActionNotice.value =
            'Unable to confirm the delivery action. Check the POS Upload '
            'before trying again.';
      }
    } else {
      deliveryActionNotice.value = status == 417 && message != null
          ? message
          : 'Failed to apply delivery action';
    }
  }

  String? _deliveryServerMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      try {
        final raw = data['_server_messages'];
        final messages = raw is String ? jsonDecode(raw) : raw;
        if (messages is List) {
          for (final entry in messages.reversed) {
            final detail = entry is String ? jsonDecode(entry) : entry;
            final message = detail is Map ? detail['message'] : null;
            if (message is String && message.trim().isNotEmpty) {
              return message.trim();
            }
          }
        }
      } on FormatException {
        // Frappe also reports the exception on the outer response.
      }
    }
    final message = extractDioError(error, '');
    return message.isEmpty ? null : message;
  }

  // ── Linked document ────────────────────────────────────────────────────────

  Future<void> fetchLinkedDocument() async {
    final upload = posUpload.value;
    if (upload == null || isClosed) return;
    final generation = _documentGeneration;
    final request = ++_linkedDocumentRequest;
    bool isCurrent() =>
        _isCurrentDocument(generation) && request == _linkedDocumentRequest;
    final prefix = name.length >= 2 ? name.substring(0, 2).toUpperCase() : '';
    if (prefix == 'ML' || prefix == 'KA') {
      await _fetchDeliveryNote(upload, isCurrent);
    } else if (prefix == 'MX' || prefix == 'KX') {
      await _fetchStockEntry(upload, isCurrent);
    }
  }

  Future<void> _fetchDeliveryNote(
    PosUpload upload,
    bool Function() isCurrent,
  ) async {
    isLoadingLinked.value = true;
    linkedDocType.value = LinkedDocType.deliveryNote;
    linkedDocName.value = '';
    linkedDocCreation.value = '';
    linkedDeliveryNote.value = null;
    deliveryNote.value = null;
    resolvedSerials.clear();
    _slipLoader.clear();
    _applyPacking();
    try {
      final link = await _dnProvider.resolvePosUploadDeliveryNote(upload);
      if (!isCurrent()) return;
      final dnName = link.name;
      if (dnName == null) {
        linkedDeliveryNote.value = link;
        linkedDocType.value = LinkedDocType.none;
        activeCaseFilter.value = null;
        return;
      }

      final response = await _dnProvider.getDeliveryNote(dnName);
      if (!isCurrent()) return;
      final data = response.data is Map ? response.data['data'] : null;
      if (response.statusCode != 200 || data is! Map<String, dynamic>) {
        throw const FormatException('Unable to read Delivery Note');
      }
      final dn = DeliveryNote.fromJson(data);
      linkedDeliveryNote.value = link;
      linkedDocName.value = dnName;
      deliveryNote.value = dn;
      linkedDocCreation.value = dn.creation;
      _buildSerialMap(
        posItems: upload.items,
        matchSerial: (idx) => dn.items
            .firstWhereOrNull(
              (i) => i.customInvoiceSerialNumber == idx.toString(),
            )
            ?.customInvoiceSerialNumber,
      );
      _applyPacking();
      isLoadingLinked.value = false;
      await _slipLoader.load(dnName);
    } catch (_) {
      if (!isCurrent()) return;
      linkedDeliveryNote.value = const PosUploadDeliveryNoteLink.unavailable();
      linkedDocType.value = LinkedDocType.none;
      activeCaseFilter.value = null;
    } finally {
      if (isCurrent()) isLoadingLinked.value = false;
    }
  }

  Future<void> _fetchStockEntry(
    PosUpload upload,
    bool Function() isCurrent,
  ) async {
    isLoadingLinked.value = true;
    // Packing does not apply: a Packing Slip needs a Delivery Note.
    linkedDocType.value = LinkedDocType.stockEntry;
    _stockEntryDocstatus.value = null;
    _stockEntryRead.value = true;
    resolvedSerials.clear();
    try {
      final listResp = await _seProvider.getStockEntries(
        limit: 1,
        // The entry that delivers the order, a submitted one first. As in Desk.
        filters: {
          'custom_reference_no': name,
          'purpose': 'Material Issue',
          'docstatus': ['<', 2],
        },
        orderBy: 'docstatus desc, creation desc',
      );
      if (!isCurrent()) return;
      if (listResp.statusCode == 200 &&
          (listResp.data['data'] as List?)?.isNotEmpty == true) {
        final seName = (listResp.data['data'] as List).first['name'].toString();
        linkedDocName.value = seName;
        final detailResp = await _seProvider.getStockEntry(seName);
        if (!isCurrent()) return;
        if (detailResp.statusCode == 200 && detailResp.data['data'] != null) {
          final se = StockEntry.fromJson(detailResp.data['data']);
          _stockEntryDocstatus.value = se.docstatus;
          linkedDocCreation.value =
              detailResp.data['data']['creation']?.toString() ?? '';
          _buildSerialMap(
            posItems: upload.items,
            matchSerial: (idx) => se.items
                .firstWhereOrNull((i) => se.items.indexOf(i) + 1 == idx)
                ?.customInvoiceSerialNumber,
          );
        }
      } else {
        linkedDocName.value = '';
        linkedDocType.value = LinkedDocType.none;
        linkedDocCreation.value = '';
      }
    } catch (_) {
      if (!isCurrent()) return;
      _stockEntryRead.value = false;
      linkedDocType.value = LinkedDocType.none;
      linkedDocCreation.value = '';
    } finally {
      if (isCurrent()) isLoadingLinked.value = false;
    }
  }

  // ── Packing Slip layer ─────────────────────────────────────────────────────

  /// Works out everything shown about packing from the slip rows and the
  /// Delivery Note, whenever either is read again.
  void _applyPacking() {
    final upload = posUpload.value;
    final note = deliveryNote.value;
    final read = _slipLoader.rows.value;
    lineOverview.value = upload == null || note == null
        ? null
        : PackingOverview.compute(
            posItems: upload.items,
            noteItems: note.items,
            slips: null,
            noteDocstatus: note.docstatus,
          );
    if (upload == null || note == null || read == null) {
      // [noteFilter] stays: nothing is filtered without the lines, and a
      // reload passes through here before the slips are read again.
      packing.value = null;
      packingSlips.clear();
      resolvedPsItems.clear();
      caseOptions.clear();
      _applyFilters();
      return;
    }

    packing.value = PackingOverview.compute(
      posItems: upload.items,
      noteItems: note.items,
      slips: read.rows,
      noteDocstatus: note.docstatus,
    );
    // Open on the lines that are on the note; there is nothing to choose when
    // all of them are, or none.
    if (!hasNoteSplit) {
      noteFilter.value = NoteLineFilter.all;
    } else if (!_noteFilterPicked) {
      noteFilter.value = NoteLineFilter.onNote;
    }
    final slips = buildPackingSlips(
      rows: PackingOverview.counted(read.rows ?? const [], note.docstatus),
      note: note,
    );
    packingSlips.assignAll(slips);

    final entries = <int, List<PsItemEntry>>{};
    for (final slip in slips) {
      for (final item in slip.items) {
        final serial = int.tryParse(item.customInvoiceSerialNumber ?? '');
        if (serial == null) continue;
        (entries[serial] ??= []).add(
          PsItemEntry(
            psName: slip.name,
            fromCaseNo: slip.fromCaseNo,
            toCaseNo: slip.toCaseNo,
            isDraft: slip.docstatus == 0,
            item: item,
          ),
        );
      }
    }
    resolvedPsItems.value = entries;

    // One chip per slip, with the quantity in it.
    caseOptions.assignAll([
      for (final slip in slips)
        CaseOption(
          psName: slip.name,
          fromCaseNo: slip.fromCaseNo,
          toCaseNo: slip.toCaseNo,
          totalQty: slip.totalQty,
        ),
    ]);
    final selected = activeCaseFilter.value;
    if (selected != null) {
      activeCaseFilter.value = caseOptions.firstWhereOrNull(
        (option) => option.psName == selected.psName,
      );
    }
    _applyFilters();
  }

  // ── Serial map helper ──────────────────────────────────────────────────────

  void _buildSerialMap({
    required List<PosUploadItem> posItems,
    required String? Function(int idx) matchSerial,
  }) {
    final map = <int, String?>{};
    for (final item in posItems) {
      map[item.idx] = matchSerial(item.idx);
    }
    resolvedSerials.value = map;
  }

  // ── Search + Case filter ───────────────────────────────────────────────────

  void filterByText(String query) {
    searchQuery.value = query;
    _applyFilters();
  }

  // Keep the old name as an alias so existing call-sites don't break.
  void filterItems(String query) => filterByText(query);

  void filterByCase(CaseOption? option) {
    activeCaseFilter.value = option;
    _applyFilters();
  }

  void clearFilters() {
    searchQuery.value = '';
    activeCaseFilter.value = null;
    if (hasNoteSplit) noteFilter.value = NoteLineFilter.all;
    _applyFilters();
  }

  void _applyFilters() {
    final allItems = posUpload.value?.items ?? [];
    var result = allItems;

    // Text filter
    final q = searchQuery.value.trim().toLowerCase();
    if (q.isNotEmpty) {
      result = result
          .where((i) => i.itemName.toLowerCase().contains(q))
          .toList();
    }

    // Delivery Note filter
    final lines = packing.value?.lines;
    final byNote = noteFilter.value;
    if (q.isEmpty && lines != null && byNote != NoteLineFilter.all) {
      final wanted = byNote == NoteLineFilter.onNote;
      result = result
          .where((i) => (lines[i.idx]?.onNote == true) == wanted)
          .toList();
    }

    // Case filter
    final caseFilter = activeCaseFilter.value;
    if (caseFilter != null && resolvedPsItems.isNotEmpty) {
      result = result.where((i) {
        final entries = resolvedPsItems[i.idx] ?? [];
        return entries.any((e) => e.psName == caseFilter.psName);
      }).toList();
    }

    filteredItems.assignAll(result);
  }

  // ── Save ───────────────────────────────────────────────────────────────────

  @override
  Future<void> reloadDocument() async {
    if (await _refreshDocument()) {
      GlobalSnackbar.success(message: 'Document reloaded successfully');
    }
  }

  // ── Status update (write-gated) ────────────────────────────────────────────

  /// Refreshes [canWriteStatus] from the server. Fail-closed on any error.
  ///
  /// Two independent checks must both pass: doc-level write on this
  /// document, and a permlevel write rule for the `status` field. Checking
  /// only doc-level write let operators with document write but no
  /// permlevel-1 access (e.g. plain Sales User) open the dropdown, pick a
  /// value, and have the server silently discard it.
  Future<void> refreshWritePermission() async {
    final generation = _documentGeneration;
    final granted =
        await _provider.canWrite(name) &&
        await _provider.canWriteStatusField(_userRoles());
    if (_isCurrentDocument(generation)) canWriteStatus.value = granted;
  }

  Set<String> _userRoles() {
    if (!Get.isRegistered<AuthenticationController>()) return const {};
    return Get.find<AuthenticationController>().currentUser.value?.roles
            .toSet() ??
        const {};
  }

  /// Pure gate for the Status dropdown. Static so unit tests can exercise
  /// the truth table without instantiating the controller.
  static bool computeCanEditStatus({
    required bool canWritePerm,
    required bool isSaving,
    required bool isStale,
  }) => canWritePerm && !isSaving && !isStale;

  bool get canEditStatus =>
      manualStatusOptions.contains(posUpload.value?.status) &&
      _deliveryActionsReady.value &&
      !deliveryActionBusy.value &&
      computeCanEditStatus(
        canWritePerm: canWriteStatus.value,
        isSaving: isSaving.value,
        isStale: isStale.value,
      );

  /// Persists [newStatus] to the server. Callers must only enable this for
  /// users that pass [canEditStatus]; the server re-checks permission anyway.
  /// Sends `modified` so Frappe rejects the write with a
  /// TimestampMismatchError if another user changed the document meanwhile.
  Future<void> updateStatus(String newStatus) async {
    final upload = posUpload.value;
    if (upload == null || newStatus == upload.status) return;
    if (!manualStatusOptions.contains(upload.status) ||
        !manualStatusOptions.contains(newStatus)) {
      return;
    }
    if (isSaving.value) return;
    if (checkStaleAndBlock()) {
      statusEditRevision.value++;
      return;
    }
    if (!canEditStatus) return;

    final generation = _documentGeneration;
    isSaving.value = true;
    try {
      final response = await _provider.updatePosUpload(name, {
        'status': newStatus,
        'modified': upload.modified,
      });
      if (!_isCurrentDocument(generation)) return;
      if (response.statusCode == 200) {
        if (!await _refreshDocument()) return;
        // A 200 does not guarantee the change stuck: Frappe silently resets
        // permlevel-gated fields for users without write access at that
        // level. Trust only the refetched document.
        if (posUpload.value?.status == newStatus) {
          GlobalSnackbar.success(message: 'Status updated to $newStatus');
        } else {
          statusEditRevision.value++;
          GlobalSnackbar.error(
            message: 'Status change was rejected by the server',
          );
        }
      } else {
        statusEditRevision.value++;
        GlobalSnackbar.error(message: 'Failed to update status');
      }
    } catch (e) {
      if (!_isCurrentDocument(generation)) return;
      statusEditRevision.value++;
      if (!handleVersionConflict(e)) {
        GlobalSnackbar.error(message: 'Failed to update status: $e');
      }
    } finally {
      isSaving.value = false;
    }
  }

  // ── Excel export ───────────────────────────────────────────────────────────

  // Builds the xlsx and writes it to the temp directory.
  // Returns the file path on success; throws on failure.
  // The caller is responsible for opening the share sheet and handling errors.
  Future<String> buildPackingSlipExcel({
    required bool compact,
    String? sortByColumn,
  }) async {
    final upload = posUpload.value;
    if (upload == null || packingSlips.isEmpty) {
      throw Exception('No packing slip data available');
    }

    final params = _PackingSlipExcelParams(
      docName: upload.name,
      itemNameByIdx: {
        for (final item in upload.items) item.idx.toString(): item.itemName,
      },
      refCodeByIdx: {
        for (final item in upload.items) item.idx.toString(): item.refCode,
      },
      packingSlips: packingSlips.toList(),
      compact: compact,
      sortByColumn: sortByColumn,
    );

    // Runs in a background isolate — caller's UI stays responsive.
    final fileBytes = await compute(_buildPackingSlipExcel, params);

    final timestamp = DateFormat('yyyyMMdd HHmmss').format(DateTime.now());
    final safeName = upload.name.replaceAll('/', '_');
    final fileName = 'POS Upload - $safeName - Packing Slip - $timestamp';
    final tempDir = await getTemporaryDirectory();
    final filePath = '${tempDir.path}/$fileName.xlsx';
    await File(filePath).writeAsBytes(Uint8List.fromList(fileBytes));

    return filePath;
  }

  // Builds the DN xlsx and writes it to the temp directory.
  // Returns the file path on success; throws on failure.
  // The caller is responsible for opening the share sheet and handling errors.
  Future<String> buildDeliveryNoteExcel({
    required bool compact,
    String? sortByColumn,
  }) async {
    final upload = posUpload.value;
    final dn = deliveryNote.value;
    if (upload == null || dn == null) {
      throw Exception('No delivery note data available');
    }

    final params = DeliveryNoteExcelParams(
      docName: dn.name,
      itemNameByIdx: {
        for (final item in upload.items) item.idx.toString(): item.itemName,
      },
      refCodeByIdx: {
        for (final item in upload.items) item.idx.toString(): item.refCode,
      },
      items: dn.items,
      compact: compact,
      sortByColumn: sortByColumn,
    );

    // Runs in a background isolate — caller's UI stays responsive.
    final fileBytes = await compute(buildDeliveryNoteExcelBytes, params);

    final timestamp = DateFormat('yyyyMMdd HHmmss').format(DateTime.now());
    final safeName = upload.name.replaceAll('/', '_');
    final fileName = 'POS Upload - $safeName - Delivery Note - $timestamp';
    final tempDir = await getTemporaryDirectory();
    final filePath = '${tempDir.path}/$fileName.xlsx';
    await File(filePath).writeAsBytes(Uint8List.fromList(fileBytes));

    return filePath;
  }

  // ── Excel post-processing helpers ───────────────────────────────────────

  /// Writes the totals-row cells for an export sheet: a 'Total' label in the
  /// first column (unless Qty itself sits there) and a filter-aware
  /// SUBTOTAL(109) sum over the Qty data range. The injected table's
  /// totalsRowCount renders this row with the table's totals styling.
  static void writeQtyTotalsRow({
    required Sheet sheet,
    required List<String> columnNames,
    required int tableStartRow,
    required int dataRowCount,
    required CellStyle style,
  }) {
    final qtyCol = columnNames.indexOf('Qty');
    if (qtyCol < 0 || dataRowCount == 0) return;

    final totalsRow = tableStartRow + 1 + dataRowCount;
    CellIndex idx(int c, int r) =>
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);

    if (qtyCol > 0) {
      sheet.cell(idx(0, totalsRow))
        ..value = TextCellValue('Total')
        ..cellStyle = style;
    }

    final colLetter = _excelColLetter(qtyCol);
    final firstDataRow = tableStartRow + 2; // 1-based Excel row
    final lastDataRow = tableStartRow + 1 + dataRowCount;
    sheet.cell(idx(qtyCol, totalsRow))
      ..value = FormulaCellValue(
        'SUBTOTAL(109,$colLetter$firstDataRow:$colLetter$lastDataRow)',
      )
      ..cellStyle = style;
  }

  // Injects a structured Excel Table into an already-encoded xlsx file.
  // The table covers the header row (row 0) plus [dataRowCount] data rows.
  // When [sumColumnName] names an existing column and data rows exist, the
  // table also declares a totals row (the builder must have written its
  // cells via writeQtyTotalsRow).
  static List<int> _injectExcelTable(
    List<int> xlsxBytes,
    List<String> columnNames,
    int dataRowCount, {
    int tableStartRow = 0,
    String tableName = 'PackingSlipTable',
    String? sumColumnName,
  }) {
    final archive = ZipDecoder().decodeBytes(xlsxBytes);
    final colCount = columnNames.length;
    final lastCol = _excelColLetter(colCount - 1);
    final hasTotals =
        sumColumnName != null &&
        dataRowCount > 0 &&
        columnNames.contains(sumColumnName);
    // tableStartRow is 0-based; Excel refs are 1-based.
    final firstExcelRow = tableStartRow + 1;
    // The autoFilter must span only header + data; the table ref also
    // includes the totals row when present.
    final dataRef = 'A$firstExcelRow:$lastCol${firstExcelRow + dataRowCount}';
    final ref = hasTotals
        ? 'A$firstExcelRow:$lastCol${firstExcelRow + dataRowCount + 1}'
        : dataRef;

    final colsBuffer = StringBuffer();
    for (int i = 0; i < colCount; i++) {
      colsBuffer.write(
        '<tableColumn id="${i + 1}" name="${_xmlEscape(columnNames[i])}"',
      );
      if (hasTotals && columnNames[i] == sumColumnName) {
        colsBuffer.write(' totalsRowFunction="sum"');
      } else if (hasTotals && i == 0) {
        colsBuffer.write(' totalsRowLabel="Total"');
      }
      colsBuffer.write('/>');
    }

    final tableXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<table xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
        ' id="1" name="$tableName" displayName="$tableName"'
        ' ref="$ref" ${hasTotals ? 'totalsRowCount="1"' : 'totalsRowShown="0"'}>'
        '<autoFilter ref="$dataRef"/>'
        '<tableColumns count="$colCount">$colsBuffer</tableColumns>'
        '<tableStyleInfo name="TableStyleMedium9" showFirstColumn="0"'
        ' showLastColumn="0" showRowStripes="1" showColumnStripes="0"/>'
        '</table>';

    const relsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1"'
        ' Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/table"'
        ' Target="../tables/table1.xml"/>'
        '</Relationships>';

    // Patch worksheet: add <tableParts> before </worksheet>
    final wsFile = archive.findFile('xl/worksheets/sheet1.xml');
    if (wsFile != null) {
      wsFile.decompress();
      var wsXml = utf8.decode(wsFile.content as List<int>);
      wsXml = wsXml.replaceFirst(
        '</worksheet>',
        '<tableParts count="1"><tablePart r:id="rId1"/></tableParts></worksheet>',
      );
      archive.addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', wsXml));
    }

    // Patch [Content_Types].xml
    final ctFile = archive.findFile('[Content_Types].xml');
    if (ctFile != null) {
      ctFile.decompress();
      var ctXml = utf8.decode(ctFile.content as List<int>);
      ctXml = ctXml.replaceFirst(
        '</Types>',
        '<Override PartName="/xl/tables/table1.xml"'
            ' ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml"/>'
            '</Types>',
      );
      archive.addFile(ArchiveFile.string('[Content_Types].xml', ctXml));
    }

    archive.addFile(ArchiveFile.string('xl/tables/table1.xml', tableXml));
    archive.addFile(
      ArchiveFile.string('xl/worksheets/_rels/sheet1.xml.rels', relsXml),
    );

    return ZipEncoder().encode(archive) ?? xlsxBytes;
  }

  // Converts a 0-based column index to an Excel column letter (0→A, 25→Z, 26→AA).
  static String _excelColLetter(int index) {
    var result = '';
    var n = index + 1;
    while (n > 0) {
      final remainder = (n - 1) % 26;
      result = String.fromCharCode(65 + remainder) + result;
      n = (n - 1) ~/ 26;
    }
    return result;
  }

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
