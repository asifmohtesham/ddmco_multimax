import 'dart:async';

import 'package:get/get.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/utils/report_error.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_grouping.dart';

import 'pos_dn_item_rate_fields.dart';

/// Controller for the "POS and Delivery Note Item Rate" report.
///
/// Status is computed SERVER-SIDE by the script report (including the
/// Item Customer Detail triple check, which 403s for non-System-Manager
/// users when read directly) — the app never re-derives it. Parsing lives
/// in pure static helpers so it can be unit-tested without GetX or the
/// network.
class PosDnItemRateController extends GetxController {
  final ApiProvider _api = Get.find<ApiProvider>();
  late final fields = ScopedReportFieldsController.forReport(posFields);
  final resultRevision = 0.obs;
  late final Worker _fieldsOwnerWorker;
  List<DeskColumn>? columns;

  // Server-computed status strings (exact).
  static const statusNew = 'New';
  static const statusMapped = 'Already mapped';
  static const statusNoDelivery = 'No delivery line';
  static const statusNoCode = 'No code';

  // ── Server-side filter state ────────────────────────────────────────────
  final posUploads = <String>[].obs;
  final customers = <String>[].obs;
  final customerGroups = <String>[].obs;
  final itemGroups = <String>[].obs;

  /// Template item codes; see [offersVariantOfFilter].
  final variantOfs = <String>[].obs;
  final fromDate = RxnString();
  final toDate = RxnString();
  final showMapped = false.obs;
  final onlyCoded = false.obs;

  // ── Client-side quick filters ───────────────────────────────────────────
  final statusFilter = 'ALL'.obs;
  final searchQuery = ''.obs;
  void setStatusFilter(String v) => statusFilter.value = v;
  void setSearchQuery(String v) => searchQuery.value = v;

  // ── Grouping (two-level, client-side) ───────────────────────────────────
  final primaryGroup = Rxn<PosDnGroupField>();
  final secondaryGroup = Rxn<PosDnGroupField>();
  final collapsedGroups = <String>{}.obs;

  /// The fields offered by the group-by bar. Variant Of needs its server
  /// column; an older script would put every row in one blank group.
  List<PosDnGroupField> get groupFields => groupFieldsFor(columns);

  static List<PosDnGroupField> groupFieldsFor(List<DeskColumn>? columns) => [
    for (final field in PosDnGroupField.values)
      if (field != PosDnGroupField.variantOf ||
          posHasColumn(columns, field.key))
        field,
  ];

  /// Drops a grouping whose column is absent from the latest result.
  void _dropUnavailableGroups() {
    final offered = groupFields;
    final primary = primaryGroup.value;
    final secondary = secondaryGroup.value;
    if (primary != null && !offered.contains(primary)) {
      setPrimaryGroup(null);
    }
    if (secondary != null && !offered.contains(secondary)) {
      setSecondaryGroup(null);
    }
  }

  /// Whether the filter sheet offers Variant Of. An older script ignores the
  /// filter, and only its columns tell the two apart, so the filter is offered
  /// until a result shows that the column is missing.
  bool get offersVariantOfFilter {
    captions.value; // [columns] is not reactive; captions change with it.
    return !hasRun.value || posHasColumn(columns, 'variant_of');
  }

  /// Drops a Variant Of filter that the server ignored, and says so: the rows
  /// on screen are not narrowed by it.
  void _dropIgnoredVariantOf() {
    if (variantOfs.isEmpty || posHasColumn(columns, 'variant_of')) return;
    clearFilter('variant_of');
    GlobalSnackbar.warning(
      title: 'Variant Of filter removed',
      message: 'The report on this server does not support it yet.',
    );
  }

  bool get isGrouped => primaryGroup.value != null;

  /// Ordered render items for the current grouping; empty when not grouped.
  List<DisplayItem> get displayItems {
    if (!isGrouped) return const [];
    final tree = groupRows(
      filteredRows,
      primaryGroup.value!,
      secondary: secondaryGroup.value,
    );
    return flattenForDisplay(tree, collapsedGroups);
  }

  void setPrimaryGroup(PosDnGroupField? f) {
    primaryGroup.value = f;
    secondaryGroup.value = sanitizeSecondary(f, secondaryGroup.value);
    collapsedGroups.clear();
  }

  void setSecondaryGroup(PosDnGroupField? f) {
    secondaryGroup.value = sanitizeSecondary(primaryGroup.value, f);
    collapsedGroups.clear();
  }

  void toggleGroupCollapsed(String key) {
    if (collapsedGroups.contains(key)) {
      collapsedGroups.remove(key);
    } else {
      collapsedGroups.add(key);
    }
  }

  void expandAllGroups() => collapsedGroups.clear();

  void collapseAllGroups() {
    if (!isGrouped) return;
    final tree = groupRows(
      filteredRows,
      primaryGroup.value!,
      secondary: secondaryGroup.value,
    );
    collapsedGroups.assignAll(collapseKeysFor(tree));
  }

  // ── Result state ────────────────────────────────────────────────────────
  final reportRows = <Map<String, dynamic>>[].obs;
  final isRunning = false.obs;
  final hasRun = false.obs;
  final errorMessage = RxnString();

  // ── Active-filter chips ─────────────────────────────────────────────────
  final activeFilters = <String, String>{}.obs;

  /// Result rows after the status chip + text search are applied.
  List<Map<String, dynamic>> get filteredRows =>
      applyFilters(reportRows, statusFilter.value, searchQuery.value);

  /// Per-status row counts over the full (unfiltered) result set.
  Map<String, int> get counts => statusCounts(reportRows);

  @override
  void onInit() {
    super.onInit();
    var owner = fields.ownerGeneration;
    _fieldsOwnerWorker = ever(fields.state, (_) {
      if (owner == fields.ownerGeneration) return;
      owner = fields.ownerGeneration;
      resultRevision.value++;
      reportRows.clear();
      columns = null;
      captions.value = const {};
      collapsedGroups.clear();
      errorMessage.value = null;
      hasRun.value = false;
      isRunning.value = false;
    });
    unawaited(fields.bind());
    // Default window: the report is ~29k rows unfiltered (MAX_JOIN_SIZE
    // caveat) — never invite a full scan.
    fromDate.value = defaultFromDate(DateTime.now());
  }

  @override
  void onClose() {
    _fieldsOwnerWorker.dispose();
    fields.dispose();
    super.onClose();
  }

  // ── Actions ─────────────────────────────────────────────────────────────

  Future<void> runReport() async {
    if (isRunning.value) return;
    isRunning.value = true;
    final owner = fields.ownerGeneration;
    resultRevision.value++;
    _rebuildActiveFilters();
    try {
      final resp = await _api.runPosDnItemRateReport(
        posUploads: posUploads.toList(),
        fromDate: fromDate.value,
        toDate: toDate.value,
        customers: customers.toList(),
        customerGroups: customerGroups.toList(),
        itemGroups: itemGroups.toList(),
        variantOfs: variantOfs.toList(),
        showMapped: showMapped.value,
        onlyCoded: onlyCoded.value,
      );
      if (isClosed || owner != fields.ownerGeneration) return;
      final message = resp.data is Map ? resp.data['message'] : null;
      final result = message is Map ? message['result'] : null;
      if (resp.statusCode == 200 && message is Map && result is List) {
        final rawColumns = message['columns'];
        final nextColumns = rawColumns is List
            ? decodePosColumns(rawColumns)
            : null;
        var rows = _parseRows(result, nextColumns ?? const []);
        if (posHasColumn(nextColumns, 'item_image')) {
          rows = absoluteImages(rows, _api.baseUrl);
        } else {
          // Older server script: fetch the images separately.
          final codes = <String>{
            for (final r in rows)
              if ((r['item_code'] ?? '').toString().isNotEmpty)
                r['item_code'].toString(),
          }.toList();
          if (codes.isNotEmpty) {
            try {
              final imgMap = await _api.getItemImages(codes);
              rows = attachImages(rows, imgMap, _api.baseUrl);
            } catch (_) {
              // Image enrichment is best-effort; rows still render without it.
            }
          }
        }
        if (isClosed || owner != fields.ownerGeneration) return;
        columns = nextColumns;
        fields.replaceDefinition(posFieldsFor(nextColumns));
        captions.value = Map.unmodifiable({
          for (final column in nextColumns ?? const <DeskColumn>[])
            if (column.label.trim().isNotEmpty) column.fieldname: column.label,
        });
        _dropUnavailableGroups();
        _dropIgnoredVariantOf();
        reportRows.assignAll(rows);
        hasRun.value = true;
        errorMessage.value = null;
      } else {
        throw const FormatException('POS and Delivery Note Item Rate results');
      }
    } catch (e) {
      if (isClosed || owner != fields.ownerGeneration) return;
      final message = readableReportError(e, reportName: 'POS & DN Item Rate');
      errorMessage.value = message;
      GlobalSnackbar.error(title: 'Report Error', message: message);
    } finally {
      if (!isClosed && owner == fields.ownerGeneration) {
        isRunning.value = false;
      }
    }
  }

  final captions = Rx<Map<String, String>>(const {});

  void addTo(RxList<String> list, String value) {
    final v = value.trim();
    if (v.isEmpty || list.contains(v)) return;
    list.add(v);
  }

  void removeFrom(RxList<String> list, String value) => list.remove(value);

  void clearFilters() {
    posUploads.clear();
    customers.clear();
    customerGroups.clear();
    itemGroups.clear();
    variantOfs.clear();
    fromDate.value = defaultFromDate(DateTime.now());
    toDate.value = null;
    showMapped.value = false;
    onlyCoded.value = false;
    statusFilter.value = 'ALL';
    searchQuery.value = '';
    primaryGroup.value = null;
    secondaryGroup.value = null;
    collapsedGroups.clear();
    activeFilters.clear();
  }

  void clearFilter(String key) {
    switch (key) {
      case 'pos_upload':
        posUploads.clear();
      case 'from_date':
        fromDate.value = null;
      case 'to_date':
        toDate.value = null;
      case 'customer':
        customers.clear();
      case 'customer_group':
        customerGroups.clear();
      case 'item_group':
        itemGroups.clear();
      case 'variant_of':
        variantOfs.clear();
      case 'show_mapped':
        showMapped.value = false;
      case 'only_coded':
        onlyCoded.value = false;
    }
    activeFilters.remove(key);
  }

  void _rebuildActiveFilters() {
    final m = <String, String>{};
    if (posUploads.isNotEmpty) m['pos_upload'] = 'POS: ${posUploads.length}';
    if ((fromDate.value ?? '').isNotEmpty) {
      m['from_date'] = 'From ${fromDate.value}';
    }
    if ((toDate.value ?? '').isNotEmpty) m['to_date'] = 'To ${toDate.value}';
    if (customerGroups.isNotEmpty) {
      m['customer_group'] = 'Groups: ${customerGroups.length}';
    }
    if (customers.isNotEmpty) m['customer'] = 'Customers: ${customers.length}';
    if (itemGroups.isNotEmpty) {
      m['item_group'] = 'Item Groups: ${itemGroups.length}';
    }
    if (variantOfs.isNotEmpty) {
      m['variant_of'] = 'Variant Of: ${variantOfs.length}';
    }
    if (showMapped.value) m['show_mapped'] = 'Include Mapped Codes';
    if (onlyCoded.value) m['only_coded'] = 'Has Customer Code';
    activeFilters.assignAll(m);
  }

  // ── Static parsers (pure) ───────────────────────────────────────────────

  /// Rows from a `query_report.run` `message`. Tolerates both row shapes:
  /// keyed maps (this report's normal output) and positional lists (zipped
  /// against `columns[].fieldname`).
  static List<Map<String, dynamic>> parseRows(dynamic message) {
    if (message is! Map) return [];
    final result = message['result'];
    if (result is! List) return [];
    final descriptors = message['columns'];
    return _parseRows(
      result,
      descriptors is List ? decodePosColumns(descriptors) : const [],
    );
  }

  static List<Map<String, dynamic>> _parseRows(
    List<dynamic> result,
    List<DeskColumn> columns,
  ) {
    const known = {statusNew, statusMapped, statusNoDelivery, statusNoCode};
    return [
      for (final element in result)
        if (decodeDeskRow(element, columns) case final row?
            when known.contains(row['status']?.toString()))
          row,
    ];
  }

  /// Row count per server `status` value.
  static Map<String, int> statusCounts(List<Map<String, dynamic>> rows) {
    final counts = <String, int>{};
    for (final r in rows) {
      final s = (r['status'] ?? '').toString();
      if (s.isEmpty) continue;
      counts[s] = (counts[s] ?? 0) + 1;
    }
    return counts;
  }

  /// Applies the status chip ('ALL' = no-op) and a case-insensitive text
  /// query over the code / item / customer / voucher fields.
  static List<Map<String, dynamic>> applyFilters(
    List<Map<String, dynamic>> rows,
    String status,
    String query,
  ) {
    Iterable<Map<String, dynamic>> out = rows;
    if (status != 'ALL') {
      out = out.where((r) => (r['status'] ?? '').toString() == status);
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      const searched = [
        'ref_code',
        'item_code',
        'variant_of',
        'dn_item',
        'upload_item',
        'customer',
        'dn_name',
        'pos_upload',
        'item_group',
        'customer_group',
        'upload_qty',
        'upload_rate',
        'dn_qty',
      ];
      out = out.where(
        (r) => searched.any(
          (f) => (r[f] ?? '').toString().toLowerCase().contains(q),
        ),
      );
    }
    return out.toList();
  }

  /// 30 days before [now], formatted yyyy-MM-dd.
  static String defaultFromDate(DateTime now) {
    final d = now.subtract(const Duration(days: 30));
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Returns [rows] with an absolute `item_image` URL set from [imgMap]
  /// (keyed by item code). Relative frappe paths are prefixed with [baseUrl]
  /// (one trailing slash trimmed); `http…` values are kept as-is; rows whose
  /// code has no image are left untouched. Mirrors Stock Balance.
  static List<Map<String, dynamic>> attachImages(
    List<Map<String, dynamic>> rows,
    Map<String, String> imgMap,
    String baseUrl,
  ) {
    if (imgMap.isEmpty) return rows;
    return rows.map((r) {
      final code = (r['item_code'] ?? '').toString();
      final img = imgMap[code];
      if (img == null || img.isEmpty) return r;
      return {...r, 'item_image': _absoluteUrl(img, baseUrl)};
    }).toList();
  }

  /// Returns [rows] with the server's own `item_image` values made absolute.
  /// The report already sends absolute URLs; a relative path is prefixed with
  /// [baseUrl] as in [attachImages]. Rows without an image are left untouched.
  static List<Map<String, dynamic>> absoluteImages(
    List<Map<String, dynamic>> rows,
    String baseUrl,
  ) => [
    for (final r in rows)
      if ((r['item_image'] ?? '').toString().trim() case final img
          when img.isNotEmpty)
        {...r, 'item_image': _absoluteUrl(img, baseUrl)}
      else
        r,
  ];

  static String _absoluteUrl(String image, String baseUrl) {
    if (image.startsWith('http')) return image;
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return '$base$image';
  }

  /// Row count + summed quantity columns over [rows]. Rate is intentionally
  /// NOT summed (summing rates across items is meaningless). Non-numeric /
  /// null qty values contribute 0.
  static Map<String, num> sumTotals(List<Map<String, dynamic>> rows) {
    num pos = 0, dn = 0;
    for (final r in rows) {
      pos += _numOrZero(r['upload_qty']);
      dn += _numOrZero(r['dn_qty']);
    }
    return {'count': rows.length, 'pos_qty': pos, 'dn_qty': dn};
  }

  static num _numOrZero(dynamic v) =>
      v is num ? v : (num.tryParse(v?.toString() ?? '') ?? 0);
}
