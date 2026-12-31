import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:get/get.dart' hide Response;
import 'package:dio/dio.dart';
import 'package:collection/collection.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/models/scan_result_model.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/providers/delivery_note_provider.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/data/services/permission_service.dart';
import 'package:multimax/app/data/services/scan_service.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_controller.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';
import 'package:multimax/app/modules/home/rack_contents_logic.dart'
    show itemImageUrl;
import 'package:multimax/app/data/services/data_wedge_service.dart';
import 'package:multimax/app/data/mixins/optimistic_locking_mixin.dart';
import 'package:multimax/app/data/mixins/realtime_sync_mixin.dart';
import 'package:multimax/app/shared/item_sheet/serial_field_mixin.dart';
import 'package:multimax/app/shared/item_sheet/universal_item_form_sheet.dart';
import 'package:multimax/app/shared/item_sheet/widgets/shared_invoice_serial_number_field.dart';
import 'package:multimax/app/shared/pos_upload/packing_slip_loader.dart';
import 'package:multimax/app/modules/packing_slip/form/dn_scan_item_matcher.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_case.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_fields.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/ps_serial_balance.dart';
import 'package:multimax/app/modules/packing_slip/form/ps_serial_options.dart';
import 'package:multimax/app/modules/packing_slip/form/ps_dn_reference_resolver.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_item_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_item_form_sheet.dart'
    show BatchDisplayTile;
import 'package:multimax/app/modules/global_widgets/save_icon_button.dart';

/// What the form knows of the Delivery Note's other Packing Slips.
///
/// * [none]    – no Delivery Note yet, so nothing to ask for.
/// * [loading] – the first answer is still to come.
/// * [counted] – their rows are counted.
/// * [stale]   – a refresh did not work; the rows read before are counted.
/// * [denied]  – the user may not read them.
/// * [failed]  – they could not be read.
enum OtherSlipsState { none, loading, counted, stale, denied, failed }

typedef _Scan = ({String code, DateTime at});

class PackingSlipFormController extends GetxController
    with OptimisticLockingMixin, RealtimeSyncMixin {
  final PackingSlipProvider  _provider              = Get.find<PackingSlipProvider>();
  final DeliveryNoteProvider _deliveryNoteProvider  = Get.find<DeliveryNoteProvider>();
  final PosUploadProvider    _posUploadProvider     = Get.find<PosUploadProvider>();
  final ApiProvider          _apiProvider           = Get.find<ApiProvider>();
  final DataWedgeService     _dataWedgeService      = Get.find<DataWedgeService>();
  final ScanService          _scanService           = Get.find<ScanService>();

  var itemFormKey = GlobalKey<FormState>();
  String name = Get.arguments['name'];
  String mode = Get.arguments['mode'];

  @override String get realtimeDoctype => 'Packing Slip';
  @override String get realtimeDocname => name;
  // Nothing may be saved behind the user's back while another case opens.
  @override bool get canAutoSave => switchingTo.value == null;

  var isLoading    = true.obs;
  @override var isSaving     = false.obs;
  var isScanning   = false.obs;
  @override var isDirty      = false.obs;
  var saveResult     = SaveResult.idle.obs;
  Timer? _saveResultTimer;

  void _setSaveResult(SaveResult result) {
    _saveResultTimer?.cancel();
    saveResult.value = result;
    _saveResultTimer = Timer(const Duration(seconds: 2), () {
      saveResult.value = SaveResult.idle;
    });
  }

  var isAddingItem = false.obs;
  String _originalJson = '';

  // ── EAN scan context ──────────────────────────────────────────────────────
  String currentScannedEan = '';

  /// What the open sheet may still pack on its DN row. Null means no DN row is
  /// linked, so there is no limit; 0 means the row is fully packed.
  final bsMaxQty = Rxn<double>();
  // isSheetValid shim kept until step-6.
  var isSheetValid = false.obs;

  var packingSlip        = Rx<PackingSlip?>(null);
  var linkedDeliveryNote = Rx<DeliveryNote?>(null);
  var posUpload          = Rx<PosUpload?>(null);

  /// Image of each item as the Item has it now; null for one without.
  final _itemImages = <String, String?>{}.obs;

  // ── The note's other Packing Slips ────────────────────────────────────────

  /// Reads the rows of all the note's slips when the form opens or reloads, and
  /// again whenever a slip of the note is saved in this app.
  final _slipLoader = PackingSlipLoader();
  Worker? _slipRowsWorker;
  Future<void>? _slipRead;

  /// Packed quantity by Delivery Note row, then by slip, from the last good
  /// answer; null before one. Holds this slip too, as the server has it: see
  /// [_packedInOtherSlips].
  final _packedBySlip = Rxn<Map<String, Map<String, double>>>();

  /// The rows of the last good answer, for [cases].
  final _slipRows = Rxn<List<PackingSlipRow>>();

  final otherSlips = OtherSlipsState.none.obs;
  final isRetryingOtherSlips = false.obs;

  /// The Delivery Note row that was tapped while [otherSlips] is loading.
  final waitingForDnDetail = RxnString();

  /// A slow connection must not stop packing. After this the sheet opens and
  /// says that other slips are not counted.
  static const _otherSlipsPatience = Duration(seconds: 8);

  /// The slip that is being opened in this form, '' for a new case.
  final switchingTo = RxnString();
  /// Ends with whether another case is open now.
  Future<bool>? _caseSwitch;

  /// Whether the Delivery Note is being read, and whether that failed.
  final isLoadingNote = false.obs;
  final noteFailed    = false.obs;

  late final layout = PackingSlipLayout.saved.obs;

  /// Which fields the rows of Combined show; saved per site and user.
  late final ReportFieldsController rowFields =
      ScopedReportFieldsController.forReport(packingSlipFields);

  /// Where those fields are, and how they are written.
  late final ReportFieldsLayoutController rowLayout =
      ReportFieldsLayoutController.forReport(
        rowFields,
        defaults: packingSlipFieldsLayout,
        columnChoices: const [],
        // Labels hidden before there was a Fields sheet stay hidden.
        initial: () => PackingSlipLayout.savedFieldLabels
            ? packingSlipFieldsLayout
            : withoutLabels(packingSlipFields, packingSlipFieldsLayout),
      );

  /// The fields of a row as they are now. Read inside an Obx.
  FieldsOutline get rowOutline =>
      FieldsOutline.of(rowFields.state.value, rowLayout.layout.value);

  final TextEditingController barcodeController = TextEditingController();


  var isEditing = false.obs;

  var itemFilter = ''.obs;

  var isItemSheetOpen = false.obs;

  var isLoadingItemEdit  = false.obs;
  var loadingForItemName = RxnString();

  /// Set to a DN item's row name briefly after a successful pack so the
  /// matching checklist row can flash-then-fade. Mirrors
  /// [DeliveryNoteFormController.addItem]'s `recentlyAddedItemCode` pattern;
  /// cleared automatically by [_flashRecentlyPacked] after ~1.8s.
  var recentlyPackedDnDetail = ''.obs;

  /// Bumped on every rejected/invalid scan (Strap/Buckle gate, no DN match,
  /// scan failure/error) so a [ShakeOnTrigger]-wrapped barcode field can
  /// play a brief shake — a fast, pre-attentive cue a SnackBar alone can't
  /// give. The value itself carries no meaning beyond "changed".
  var shakeTrigger = 0.obs;

  String? currentItemDnDetail;
  String? currentItemCode;
  String? currentItemName;
  String? currentBatchNo;
  String? currentUom;
  String? currentSerial;
  String? currentItemGroup;
  double? currentNetWeight;
  double? currentWeightUom;
  String? currentItemNameKey;

  /// Batch from the scan result that opened the sheet; null for tap-to-add.
  /// Narrows the serial options to rows of the scanned batch.
  String? currentScannedBatch;

  /// Reactive batch for the sheet's BatchDisplayTile — re-seeded when the
  /// sheet is re-targeted to a different serial's DN row.
  final bsBatchNo = RxnString();

  // Metadata shims kept until step-6.
  var bsItemOwner      = RxnString();

  // DataWedge hardware-scan worker.
  Worker? _scanWorker;

  bool get scanWorkerActive => _scanWorker != null;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void onInit() {
    super.onInit();
    unawaited(rowFields.bind());
    rowLayout.bind();
    _slipRowsWorker = ever(_slipLoader.rows, _onSlipRowsRead);
    _scanWorker = ever(_dataWedgeService.scannedCode, (String code) {
      // A scan under another screen belongs to that screen. A menu or dialog
      // closed over the item sheet leaves the sheet as the current route.
      if (code.isNotEmpty &&
          (isItemSheetOpen.value ||
              Get.currentRoute == AppRoutes.PACKING_SLIP_FORM)) {
        scanBarcode(code);
      }
    });

    if (mode == 'new') {
      _initNewPackingSlip();
    } else {
      fetchDocument().then((_) => initRealtimeSync());
    }
  }

  @override
  void onClose() {
    disposeRealtimeSync();
    _scanWorker?.dispose();
    _slipRowsWorker?.dispose();
    _slipLoader.dispose();
    _saveResultTimer?.cancel();
    rowLayout.dispose();
    rowFields.dispose();
    // barcodeController not disposed: see HomeController.onClose (use-after-dispose on logout).
    super.onClose();
  }

  // ── Sheet validation predicates ────────────────────────────────────────────
  // Each function answers exactly one question about validity.
  // Returns true when the sheet should be considered INVALID for that reason.

  // ---------------------------------------------------------------------------
  // Pop / discard
  // ---------------------------------------------------------------------------

  Future<void> confirmDiscard() async {
    GlobalDialog.showUnsavedChanges(
      onDiscard: () {
        isDirty.value = false;
        Get.back();
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Document init / fetch
  // ---------------------------------------------------------------------------

  // ── New-document argument extraction ───────────────────────────────────────

  /// Reads and coerces the route arguments required to bootstrap a new
  /// Packing Slip. Single responsibility: argument access and type coercion.
  /// No side effects.
  ({String dnName, String? customPoNo, int nextCaseNo}) _extractNewSlipArgs() => (
  dnName:     Get.arguments['deliveryNote'] as String? ?? '',
  customPoNo: Get.arguments['customPoNo']  as String?,
  nextCaseNo: Get.arguments['nextCaseNo']  as int? ?? 1,
  );

  // ── New-document construction ───────────────────────────────────────────────

  /// Builds the initial [PackingSlip] scaffold for a new document.
  /// Single responsibility: field mapping. Receives all values as
  /// parameters so it is pure and independently testable.
  PackingSlip _buildNewPackingSlip({
    required String  dnName,
    required int     nextCaseNo,
    String?          customPoNo,
  }) =>
      PackingSlip(
        name:         'New Packing Slip',
        deliveryNote: dnName,
        modified:     '',
        creation:     DateTime.now().toString(),
        docstatus:    0,
        status:       'Draft',
        customPoNo:   customPoNo,
        fromCaseNo:   nextCaseNo,
        toCaseNo:     nextCaseNo,
        items:        [],
        customer:     '',
      );

  // ── New-document dirty state reset ─────────────────────────────────────────

  /// Marks the controller as dirty with no saved baseline.
  /// Semantically distinct from [_updateOriginalState] (which records a
  /// fetched/saved document). A new document has no original to compare
  /// against, so the snapshot is explicitly empty.
  void _resetDirtyStateForNewDocument() {
    _originalJson = '';
    isDirty.value = true;
  }

  // ── Linked-document side-effect trigger ────────────────────────────────────

  /// Triggers async fetches for all documents that are linked to [dnName].
  /// Guard (isNotEmpty) is owned here so [_initNewPackingSlip] reads as
  /// pure policy: "if we have a DN, load its dependents."
  void _fetchLinkedDocumentsIfPresent(String dnName) {
    if (dnName.isEmpty) return;
    fetchLinkedDeliveryNote(dnName);
    _readOtherSlips(dnName);
  }

  // ── Orchestrator ───────────────────────────────────────────────────────────

  void _initNewPackingSlip() {
    isLoading.value = true;
    final (:dnName, :customPoNo, :nextCaseNo) = _extractNewSlipArgs();
    packingSlip.value = _buildNewPackingSlip(
      dnName:     dnName,
      nextCaseNo: nextCaseNo,
      customPoNo: customPoNo,
    );
    _resetDirtyStateForNewDocument();
    _fetchLinkedDocumentsIfPresent(dnName);
    isLoading.value = false;
  }

  // ── Response validation ────────────────────────────────────────────────────

  /// Returns true when [response] carries a valid, non-null data payload.
  /// Single responsibility: success-gate check, reusable across all fetch
  /// methods (fetchLinkedDeliveryNote, fetchPosUpload).
  bool _isSuccessResponse(Response response) =>
      response.statusCode == 200 && response.data['data'] != null;

  // ── Document hydration ─────────────────────────────────────────────────────

  /// Deserialises the raw API map into a [PackingSlip], writes it to the
  /// reactive [packingSlip] observable, and anchors the clean-state snapshot.
  /// Single responsibility: reactive state population for a fetched document.
  void _hydratePackingSlip(Map<String, dynamic> data) {
    final slip = PackingSlip.fromJson(data);
    final before = packingSlip.value;
    packingSlip.value = slip;
    _itemsRead = slip.items;
    _saveMessage = null;
    _updateOriginalState(slip);
    // A reload that finds the slip saved, submitted or cancelled elsewhere.
    if (before != null &&
        before.name == slip.name &&
        before.modified != slip.modified) {
      PackingSlipProvider.notifyChanged(slip.deliveryNote);
    }
  }

  // ── Fetch error handlers ───────────────────────────────────────────────────

  /// Called when the server responds but the payload is missing or status
  /// is non-200. Distinct from a network/exception failure.
  void _onFetchPackingSlipBadResponse() =>
      GlobalSnackbar.error(message: 'Failed to fetch packing slip details');

  /// Called when an exception is thrown during the fetch (network error,
  /// timeout, parse failure). Receives the raw error for diagnostics.
  void _onFetchPackingSlipError(Object e) =>
      GlobalSnackbar.failure(e, 'Failed to load data');

  // ── Orchestrator ───────────────────────────────────────────────────────────

  /// Reads of the slip started, and the latest of them that was shown with its
  /// rows.
  int _reads = 0;
  int _lastRead = 0;
  List<PackingSlipItem>? _itemsRead;

  Future<void> fetchDocument() async {
    final asked = name;
    isLoading.value = true;
    final saves = _saves;
    final items = packingSlip.value?.items;
    final read = ++_reads;
    try {
      final response = await _provider.getPackingSlip(asked);
      // Another case was opened meanwhile.
      if (asked != name) return;
      // The answer is older than what the form holds: rows were packed or
      // saved while it was on its way, or a later read has answered. Rows from
      // an earlier read are no reason to keep them.
      final now = packingSlip.value?.items;
      if (isSaving.value ||
          saves != _saves ||
          read < _lastRead ||
          !(identical(items, now) || identical(_itemsRead, now))) {
        return;
      }
      _lastRead = read;
      if (_isSuccessResponse(response)) {
        _hydratePackingSlip(response.data['data']);
        _fetchLinkedDocumentsIfPresent(packingSlip.value!.deliveryNote);
      } else {
        _onFetchPackingSlipBadResponse();
      }
    } catch (e) {
      _onFetchPackingSlipError(e);
    } finally {
      isLoading.value = false;
    }
  }

  // ── DN hydration ───────────────────────────────────────────────────────────

  /// Deserialises the raw API map into a [DeliveryNote] and writes it to the
  /// [linkedDeliveryNote] observable.
  /// Single responsibility: reactive state population for the linked DN.
  void _hydrateLinkedDeliveryNote(Map<String, dynamic> data) {
    linkedDeliveryNote.value = DeliveryNote.fromJson(data);
  }

  // ── POS Upload side-effect trigger ─────────────────────────────────────────

  /// Triggers [fetchPosUpload] when the given [DeliveryNote] carries a
  /// non-empty PO number.
  /// Single responsibility: POS Upload conditional fetch guard.
  void _fetchPosUploadIfPresent(DeliveryNote dn) {
    if (dn.poNo != null && dn.poNo!.isNotEmpty) fetchPosUpload(dn.poNo!);
  }

  // ── Customer back-fill ─────────────────────────────────────────────────────

  /// Copies the DN customer onto the current packing slip when the slip has
  /// no customer set yet.
  ///
  /// Also re-anchors the clean-state snapshot for edit-mode documents so
  /// the back-fill is not treated as a dirty change by [_checkForChanges].
  ///
  /// Single responsibility: customer field propagation from linked DN to slip.
  /// Two distinct invariants owned here:
  ///   1. Only back-fill when slip.customer is null or empty.
  ///   2. Only re-anchor the snapshot when not in new-document mode.
  void _backfillCustomerFromDn(DeliveryNote dn) {
    final slip = packingSlip.value;
    if (slip == null) return;
    final customerMissing =
        slip.customer == null || slip.customer!.isEmpty;
    if (!customerMissing) return;
    packingSlip.value = slip.copyWith(customer: dn.customer);
    if (mode != 'new') _updateOriginalState(packingSlip.value!);
  }

  // ── dn_detail refresh ─────────────────────────────────────────────────────

  /// Ensures every in-memory packing slip item has a [dnDetail] that
  /// corresponds to an actual row in the just-loaded [dn].
  ///
  /// Two cases are handled:
  ///   • **Empty** – the Frappe REST API returned [dn_detail] as null (e.g.
  ///     field-permission restriction).  Stored as '' by [PackingSlipItem.fromJson].
  ///   • **Stale** – the stored value is non-empty but no longer exists as a
  ///     row name in [dn] (e.g. the DN was amended and items were re-keyed).
  ///     Frappe silently clears stale Link values during document hydration, so
  ///     [validate_items] receives null and throws "Row N: Please provide a
  ///     valid Delivery Note Item reference."
  ///
  /// A [dnDetail] is considered **valid** if it appears in the set of names
  /// returned by the current DN GET response. If it is missing or stale we
  /// attempt an unambiguous re-match using:
  ///   1. [itemCode] equals the slip item's [itemCode].
  ///   2. [customInvoiceSerialNumber] (or sentinel '0') matches.
  ///   3. [batchNo] matches when the slip item carries a non-empty batch.
  ///
  /// Intentionally does NOT call [_updateOriginalState] after patching — the
  /// corrected values ride along on the next user-triggered save, keeping the
  /// dirty-state logic intact.
  void _refreshDnDetails(DeliveryNote dn) {
    final slip = packingSlip.value;
    if (slip == null) return;

    final result = resolveDnReferences(
      slipItems:    slip.items,
      dnItems:      dn.items,
      remainingQty: _calcRemainingQtyForDnItem,
    );

    if (result.fixed > 0) {
      packingSlip.value = slip.copyWith(items: result.items);
      _checkForChanges();
    }
  }

  // ── DN-reference validity (Items-tab indicator) ────────────────────────────

  /// Names of the linked DN's item rows that are valid link targets.
  Set<String> get _validDnNames =>
      validDnItemNames(linkedDeliveryNote.value?.items ?? const []);

  /// Slip rows whose `dn_detail` is empty or stale (would block ERPNext submit).
  /// Empty while the linked DN is not loaded — validity is unknown then.
  List<PackingSlipItem> get unlinkedItems {
    if (linkedDeliveryNote.value == null) return const [];
    final names = _validDnNames;
    return packingSlip.value?.items
            .where((i) => !isSlipItemLinked(i, names))
            .toList() ??
        const [];
  }

  /// Reactive validity status consumed by [PackingSlipDnLinkBanner].
  DnRefStatus get dnRefStatus => computeDnRefStatus(
        items:      packingSlip.value?.items ?? const [],
        validNames: _validDnNames,
        dnLoaded:   linkedDeliveryNote.value != null,
      );

  // ── User-triggered reference resolution ────────────────────────────────────

  /// Re-matches orphaned `dn_detail` references and persists the slip so it
  /// becomes immediately submittable in ERPNext. Guarded to draft documents
  /// with a loaded Delivery Note.
  Future<void> resolveDnReferencesAndSave() async {
    final dn   = linkedDeliveryNote.value;
    final slip = packingSlip.value;
    if (dn == null || slip == null) {
      GlobalSnackbar.error(message: 'Delivery Note not loaded yet.');
      return;
    }
    if (slip.docstatus != 0) return;

    final result = resolveDnReferences(
      slipItems:    slip.items,
      dnItems:      dn.items,
      remainingQty: _calcRemainingQtyForDnItem,
    );

    if (result.fixed > 0) {
      packingSlip.value = slip.copyWith(items: result.items);
      _checkForChanges();
      if (isDirty.value) await saveDocument();
    }

    // saveDocument() swallows errors and shows its own snackbar; if the patch
    // failed to persist, isDirty stays true — suppress the success message so
    // the user isn't told the links were saved when they weren't.
    final saveFailed = result.fixed > 0 && isDirty.value;
    if (!saveFailed) {
      _announceResolveResult(result.fixed, result.unresolved);
    }
  }

  /// Surfaces the outcome of [resolveDnReferencesAndSave] as a snackbar.
  void _announceResolveResult(int fixed, int unresolved) {
    if (fixed == 0 && unresolved == 0) {
      GlobalSnackbar.info(
          message: 'All items already linked to the Delivery Note.');
      return;
    }
    final parts = <String>[];
    if (fixed > 0) parts.add('Linked $fixed item(s) to the Delivery Note');
    if (unresolved > 0) {
      parts.add('$unresolved could not be matched — remove them to proceed');
    }
    final msg = parts.join('. ');
    if (unresolved > 0) {
      GlobalSnackbar.warning(message: msg);
    } else {
      GlobalSnackbar.success(message: msg);
    }
  }

  // ── Fetch error handler ────────────────────────────────────────────────────

  /// Called when an exception is thrown during the linked DN fetch.
  /// Logs silently — a missing linked DN is non-fatal; the slip can still
  /// be viewed without its DN context.
  void _onFetchLinkedDeliveryNoteError(Object e) =>
      log('Failed to fetch linked DN: $e');

  // ── Orchestrator ───────────────────────────────────────────────────────────

  Future<void> fetchLinkedDeliveryNote(String dnName) async {
    isLoadingNote.value = true;
    noteFailed.value    = false;
    try {
      final response = await _deliveryNoteProvider.getDeliveryNote(dnName);
      if (_isSuccessResponse(response)) {
        _hydrateLinkedDeliveryNote(response.data['data']);
        _fetchPosUploadIfPresent(linkedDeliveryNote.value!);
        _backfillCustomerFromDn(linkedDeliveryNote.value!);
        if (unlinkedItems.isNotEmpty) await _waitForOtherSlips();
        if (isClosed) return;
        _refreshDnDetails(linkedDeliveryNote.value!);
      } else {
        noteFailed.value = true;
      }
    } catch (e) {
      noteFailed.value = linkedDeliveryNote.value == null;
      _onFetchLinkedDeliveryNoteError(e);
    } finally {
      isLoadingNote.value = false;
      // Also without the note: the case is shown then too.
      if (!isClosed) unawaited(_readItemImages());
    }
  }

  /// Reads the images of all items on the note and in the open case, or with
  /// [onlyNew] of those not read before.
  Future<void> _readItemImages({bool onlyNew = false}) async {
    final codes = {
      ...?linkedDeliveryNote.value?.items.map((row) => row.itemCode),
      ...?packingSlip.value?.items.map((item) => item.itemCode),
    }..removeWhere(
        (code) =>
            code.isEmpty || (onlyNew && _itemImages.containsKey(code)),
      );
    if (codes.isEmpty) return;
    final images = await _apiProvider.getItemImages(codes.toList());
    // No image at all may be a failed read: it is asked for again.
    if (isClosed || images.isEmpty) return;
    _itemImages.addAll({
      for (final code in codes) code: images[code] ?? _itemImages[code],
    });
  }

  Future<void> fetchPosUpload(String posName) async {
    try {
      final response = await _posUploadProvider.getPosUpload(posName);
      if (response.statusCode == 200 && response.data['data'] != null) {
        posUpload.value = PosUpload.fromJson(response.data['data']);
      }
    } catch (e) {
      log('Failed to fetch linked POS Upload: $e');
    }
  }

  // ── Other Packing Slips of the note ───────────────────────────────────────

  void _readOtherSlips(String dnName) {
    if (otherSlips.value == OtherSlipsState.none) {
      otherSlips.value = OtherSlipsState.loading;
    }
    _slipRead = _slipLoader.load(dnName);
  }

  Future<void> retryOtherSlips() async {
    if (isRetryingOtherSlips.value) return;
    isRetryingOtherSlips.value = true;
    try {
      await _slipLoader.refresh();
    } finally {
      isRetryingOtherSlips.value = false;
    }
  }

  void _onSlipRowsRead(PackingSlipRows? read) {
    if (read == null) {
      // The slip was moved to another Delivery Note.
      _packedBySlip.value = null;
      _slipRows.value     = null;
      otherSlips.value = OtherSlipsState.loading;
    } else if (read.rows case final rows?) {
      final packed = <String, Map<String, double>>{};
      for (final row in rows) {
        final dnDetail = row.dnDetail;
        if (dnDetail == null || dnDetail.isEmpty) continue;
        (packed[dnDetail] ??= {}).update(
          row.slip,
          (qty) => qty + row.qty,
          ifAbsent: () => row.qty,
        );
      }
      _packedBySlip.value = packed;
      _slipRows.value     = rows;
      otherSlips.value = OtherSlipsState.counted;
    } else if (_packedBySlip.value != null) {
      otherSlips.value = OtherSlipsState.stale;
    } else {
      otherSlips.value =
          read.failed ? OtherSlipsState.failed : OtherSlipsState.denied;
    }
    _refreshOpenSheetLimit();
  }

  /// Applies newly read slips to the sheet that is open, if any.
  void _refreshOpenSheetLimit() {
    if (!isItemSheetOpen.value ||
        !Get.isRegistered<PackingSlipItemFormController>()) {
      return;
    }
    final row = linkedDeliveryNote.value?.items
        .firstWhereOrNull((d) => d.name == currentItemDnDetail);
    if (row == null) return;
    bsMaxQty.value = _calcRemainingQtyForDnItem(
      row,
      excludeSlipItemName: isEditing.value ? currentItemNameKey : null,
    );
    Get.find<PackingSlipItemFormController>()
      ..notifySerialItemsChanged()
      ..validateSheet();
  }

  /// Waits for the first answer about the other slips, but not for ever.
  Future<void> _waitForOtherSlips() async {
    if (otherSlips.value != OtherSlipsState.loading) return;
    await _slipRead?.timeout(_otherSlipsPatience, onTimeout: () {});
  }

  /// [_waitForOtherSlips] with a spinner on the tapped row. False when the tap
  /// is to be dropped: another one is waiting, or the form was left.
  Future<bool> _waitOnRow(String? dnDetail) async {
    if (waitingForDnDetail.value != null) return false;
    waitingForDnDetail.value = dnDetail ?? '';
    try {
      await _waitForOtherSlips();
    } finally {
      waitingForDnDetail.value = null;
    }
    return !isClosed;
  }

  /// What the note's other slips, draft or submitted, hold of the Delivery Note
  /// row [dnDetail].
  ///
  /// This slip is left out: its rows come from the form, which may be ahead of
  /// the server. Until the other slips are read, the row's own `packed_qty`
  /// stands in for them; the server counts submitted slips only in it.
  double _packedInOtherSlips(String? dnDetail) {
    final slip = packingSlip.value;
    if (_packedBySlip.value case final bySlip?) {
      return (bySlip[dnDetail] ?? const <String, double>{}).entries
          .where((e) => e.key != slip?.name)
          .fold(0.0, (sum, e) => sum + e.value);
    }
    var packed = linkedDeliveryNote.value?.items
            .firstWhereOrNull((d) => d.name == dnDetail)
            ?.packedQty ??
        0.0;
    if (slip?.docstatus == 1) packed -= _packedInThisSlip(dnDetail);
    return packed < 0 ? 0 : packed;
  }

  /// A cancelled slip holds nothing.
  double _packedInThisSlip(String? dnDetail, {String? excludeSlipItemName}) =>
      packingSlip.value?.docstatus == 2
      ? 0
      : (packingSlip.value?.items ?? const <PackingSlipItem>[])
          .where((i) => i.dnDetail == dnDetail && i.name != excludeSlipItemName)
          .fold(0.0, (sum, i) => sum + i.qty);

  // ── Cases of the note ─────────────────────────────────────────────────────
  // Each case is a Packing Slip of its own. Moving to another one loads it into
  // this form; the Delivery Note and the POS Upload stay as they are.

  /// The note's slips in case order, the open one with what it holds now.
  List<PackingCase> get cases =>
      packingCases(_slipRows.value ?? const [], packingSlip.value);

  /// Unsaved work, which leaving would lose. An empty new case has none.
  bool get hasUnsavedRows =>
      isDirty.value &&
      !(packingSlip.value?.items.isEmpty == true && mode == 'new');

  bool get canSwitchCase =>
      switchingTo.value == null &&
      !isLoading.value &&
      !isScanning.value &&
      waitingForDnDetail.value == null;

  /// Until the permission is known the server decides, on save.
  bool get _mayCreate =>
      !Get.isRegistered<PermissionService>() ||
      Get.find<PermissionService>()
              .hasAccess('Packing Slip', permType: 'create') !=
          false;

  bool get canStartNewCase =>
      canSwitchCase &&
      _mayCreate &&
      packingSlip.value?.items.isNotEmpty == true &&
      !const {
        OtherSlipsState.none,
        OtherSlipsState.loading,
        OtherSlipsState.denied,
      }.contains(otherSlips.value) &&
      unpackedRows.isNotEmpty;

  Future<void> openCase(PackingCase target) async {
    if (target.isOpen) return;
    await _switchCase(target.slip, () async {
      final response = await _provider.getPackingSlip(target.slip);
      if (isClosed) return false;
      if (!_isSuccessResponse(response)) {
        _onFetchPackingSlipBadResponse();
        return false;
      }
      _enterCase(PackingSlip.fromJson(response.data['data']), 'edit');
      return true;
    });
  }

  /// Starts the next case. It reaches the server with its first item.
  Future<void> newCase() async {
    if (!canStartNewCase) return;
    await _switchCase('', () async {
      // Somebody else may have started a case since the rows were read.
      await _slipLoader.refresh();
      if (isClosed) return false;
      if (otherSlips.value != OtherSlipsState.counted) {
        GlobalSnackbar.error(
          message: 'The case numbers in use could not be read. Try again.',
        );
        return false;
      }
      final slip = packingSlip.value!;
      final last = cases.fold(0, (no, c) => math.max(no, c.lastCaseNo));
      _enterCase(
        _buildNewPackingSlip(
          dnName:     slip.deliveryNote,
          nextCaseNo: last + 1,
          customPoNo: slip.customPoNo,
        ).copyWith(customer: slip.customer),
        'new',
      );
      return true;
    });
  }

  /// Leaves the open case and runs [enter]. A scan waits until this is done.
  Future<void> _switchCase(String target, Future<bool> Function() enter) async {
    if (!canSwitchCase || _isSheetAlreadyOpen()) return;
    final done = Completer<bool>();
    var entered = false;
    _caseSwitch = done.future;
    switchingTo.value = target;
    try {
      if (await _leaveCase() && !isClosed) entered = await enter();
    } catch (e) {
      if (!isClosed) _onFetchPackingSlipError(e);
    } finally {
      switchingTo.value = null;
      _caseSwitch = null;
      done.complete(entered);
    }
  }

  Future<void> _savesDone() async {
    while (isSaving.value) {
      await isSaving.stream.firstWhere((saving) => !saving);
    }
  }

  /// The form already shows what its own save left on the server.
  @override
  Future<bool> skipRemoteUpdate(String? modified) async {
    await _savesDone();
    // The conflict dialog that is open reloads.
    return isStale.value || _ownSaves.contains(modified);
  }

  /// Saves what is unsaved. False when the user has to stay.
  Future<bool> _leaveCase() async {
    if (checkStaleAndBlock()) return false;
    // A save is followed by another when rows changed meanwhile.
    await _savesDone();
    if (!hasUnsavedRows) return true;
    await saveDocument();
    if (!isDirty.value) return true;
    // Its own dialog is open: the case changed on the server.
    if (isStale.value || isClosed) return false;
    final leave = await GlobalDialog.confirm(
      title:        'Leave without saving?',
      message:      '$openCaseLabel could not be saved. '
          'What you changed since the last save will be lost.',
      confirmText:  'Leave',
      confirmColor: AppColors.red700,
      icon:         Icons.warning_amber_rounded,
    );
    return leave == true;
  }

  /// Counts the cases opened in place; one that does not open leaves it.
  final casesEntered = 0.obs;

  void _enterCase(PackingSlip slip, String slipMode) {
    disposeRealtimeSync();
    final note = packingSlip.value?.deliveryNote;
    name = slipMode == 'new' ? '' : slip.name;
    mode = slipMode;
    isStale.value = false;
    saveResult.value = SaveResult.idle;
    recentlyPackedDnDetail.value = '';
    _packedHere.clear();
    _saveMessage = null;
    packingSlip.value = slip;
    if (slipMode == 'new') {
      _resetDirtyStateForNewDocument();
    } else {
      _updateOriginalState(slip);
    }

    if (slip.deliveryNote != note) {
      linkedDeliveryNote.value = null;
      posUpload.value          = null;
    }
    if (linkedDeliveryNote.value case final dn?) {
      _backfillCustomerFromDn(dn);
      _refreshDnDetails(dn);
      // The case may hold an item the note does not have.
      unawaited(_readItemImages(onlyNew: true));
      if (slipMode != 'new') _readOtherSlips(slip.deliveryNote);
    } else {
      _fetchLinkedDocumentsIfPresent(slip.deliveryNote);
    }
    if (slipMode != 'new') initRealtimeSync();
    casesEntered.value++;
  }

  /// 'Case 3', 'Cases 3–6', or the slip's name when it has no number.
  String get openCaseLabel =>
      cases.firstWhereOrNull((c) => c.isOpen)?.label ?? 'Packing Slip';

  // ── What is still to pack ─────────────────────────────────────────────────

  double leftOnRow(DeliveryNoteItem row) => _calcRemainingQtyForDnItem(row);

  /// The Delivery Note rows with something left, in invoice serial order.
  List<({DeliveryNoteItem row, double left})> get unpackedRows {
    final bySerial = groupBy(
      linkedDeliveryNote.value?.items ?? const <DeliveryNoteItem>[],
      (row) => row.customInvoiceSerialNumber ?? '0',
    );
    return [
      for (final serial in _allDnSerials)
        for (final row in bySerial[serial]!)
          if (leftOnRow(row) case final left when left > 0)
            (row: row, left: left),
    ];
  }

  /// The Delivery Note rows [filter] shows.
  bool isRowIn(String filter, DeliveryNoteItem row) => switch (filter) {
    'Pending' => leftOnRow(row) > 0,
    'Completed' => leftOnRow(row) <= 0,
    _ => true,
  };

  /// The rows [filter] shows, by invoice serial, in serial order.
  Map<String, List<DeliveryNoteItem>> rowsIn(String filter) {
    final bySerial = groupBy(
      (linkedDeliveryNote.value?.items ?? const <DeliveryNoteItem>[])
          .where((row) => isRowIn(filter, row)),
      (row) => row.customInvoiceSerialNumber ?? '0',
    );
    return {
      for (final serial in _allDnSerials)
        if (bySerial[serial] case final rows?) serial: rows,
    };
  }

  /// What is still to pack of the whole note.
  double get leftOnNote =>
      unpackedRows.fold(0.0, (sum, it) => sum + it.left);

  double get noteQty => (linkedDeliveryNote.value?.items ?? const [])
      .fold(0.0, (sum, row) => sum + row.qty);

  /// What is packed of the note, never more than it asks for.
  double get packedOnNote => noteQty - leftOnNote;

  /// How many cases hold something of the note, or null while the other slips
  /// are unknown. Rows that are not linked to it count here as little as in
  /// [packedOnNote].
  int? get filledCases {
    if (!const {
      OtherSlipsState.counted,
      OtherSlipsState.stale,
    }.contains(otherSlips.value)) {
      return null;
    }
    final holding = {
      for (final row
          in linkedDeliveryNote.value?.items ?? const <DeliveryNoteItem>[])
        for (final MapEntry(:key, :value) in packedBySlip(row.name).entries)
          if (value > 0) key,
    };
    return cases
        .where((it) => holding.contains(it.slip))
        .fold<int>(0, (sum, it) => sum + it.count);
  }

  /// What each slip holds of the Delivery Note row [dnDetail].
  Map<String, double> packedBySlip(String? dnDetail) {
    final open = packingSlip.value?.name;
    final here = _packedInThisSlip(dnDetail);
    return {
      for (final MapEntry(:key, :value)
          in (_packedBySlip.value?[dnDetail] ?? const <String, double>{})
              .entries)
        if (key != open) key: value,
      if (open != null && here > 0) open: here,
    };
  }

  void _updateOriginalState(PackingSlip slip) {
    _originalJson = jsonEncode(slip.toJson());
    isDirty.value = false;
  }

  void _checkForChanges() {
    if (packingSlip.value == null) return;
    if (mode == 'new') { isDirty.value = true; scheduleAutoSave(); return; }
    final currentJson = jsonEncode(packingSlip.value!.toJson());
    isDirty.value = currentJson != _originalJson;
    if (isDirty.value) scheduleAutoSave();
  }

  // ── POS qty cap helpers ────────────────────────────────────────────────────

  /// Returns true when no POS Upload document is currently loaded.
  ///
  /// When the upload is absent the quantity cap is undefined — callers that
  /// need a numeric sentinel should return [double.infinity] (no ceiling).
  bool _isPosUploadAbsent() => posUpload.value == null;

  /// Converts an invoice serial number string to its integer index.
  ///
  /// Returns `null` when [serial] cannot be parsed as an integer, which
  /// indicates the serial does not map to any [PosUploadItem].
  int? _serialToIdx(String serial) => int.tryParse(serial);

  /// Looks up the quantity for the [PosUploadItem] matching [idx].
  ///
  /// Returns `0.0` when no item with that index exists in the loaded upload,
  /// treating an unmatched serial as a zero-quantity line rather than an
  /// uncapped one. This distinguishes "item exists but is zero" from
  /// "no upload loaded" ([double.infinity]).
  double _posItemQtyForIdx(int idx) {
    final item = posUpload.value!.items.firstWhereOrNull((i) => i.idx == idx);
    return item?.quantity.toDouble() ?? 0.0;
  }

  // ── Public cap resolver ────────────────────────────────────────────────────

  /// Returns the POS Upload quantity cap for the given invoice [serial] number.
  ///
  /// Resolution chain:
  ///   1. If no POS Upload is loaded → [double.infinity] (no ceiling; the
  ///      [SharedInvoiceSerialNumberField] badge is hidden in this state).
  ///   2. If [serial] cannot be parsed as an integer index → `0.0` (the serial
  ///      does not correspond to any POS Upload line).
  ///   3. Otherwise → the matched [PosUploadItem.quantity] as a [double], or
  ///      `0.0` if no item with that index exists.
  ///
  /// The two zero-returning branches are semantically distinct:
  ///   - An unparseable serial means the data is malformed.
  ///   - A matched-but-zero (or unmatched) item means the line is exhausted.
  /// Both safely prevent over-packing.
  double posQtyCapForSerial(String serial) {
    if (_isPosUploadAbsent()) return double.infinity;
    final idx = _serialToIdx(serial);
    if (idx == null) return 0.0;
    return _posItemQtyForIdx(idx);
  }

  /// External-system demand qty for [serial], for display as the top of the
  /// fulfilment funnel (POS Upload Qty ≥ DN Qty ≥ Packed).
  ///
  /// Returns `null` when no POS Upload is loaded — [posQtyCapForSerial] reports
  /// that as [double.infinity] (no cap), which is not displayable, so the
  /// demand chip is hidden. Otherwise returns the matched upload qty (0.0 when
  /// the serial has no matching upload line).
  double? getPosUploadQtyForSerial(String serial) {
    final cap = posQtyCapForSerial(serial);
    return cap.isFinite ? cap : null;
  }

  /// Stock UOM for [serial], read from its DN rows for display on the qty
  /// chips. Defaults to 'Nos' (ERPNext's default stock UOM) when no DN row for
  /// the serial carries a non-empty unit.
  String getUomForSerial(String serial) {
    final uom = getDnItemsForSerial(serial)
        .firstWhereOrNull((i) => (i.uom ?? '').isNotEmpty)
        ?.uom;
    return (uom == null || uom.isEmpty) ? 'Nos' : uom;
  }

  // ── Multi-serial sheet options ─────────────────────────────────────────────

  /// Ordered serial options for the open item sheet — one per invoice serial
  /// whose DN row matches the current item (and scanned batch, when present).
  ///
  /// In edit mode the row being edited is excluded from "packed" so its own
  /// qty does not mark its serial Full (mirrors the DN dropdown semantics).
  List<PsSerialOption> serialOptionsForSheet() {
    final dn = linkedDeliveryNote.value;
    final code = currentItemCode;
    if (dn == null || code == null) return const [];
    return buildPsSerialOptions(
      items: dn.items,
      code: code,
      batch: currentScannedBatch,
      remainingQty: (row) => _calcRemainingQtyForDnItem(
        row,
        excludeSlipItemName: isEditing.value ? currentItemNameKey : null,
      ),
    );
  }

  /// Re-seeds the open add-mode sheet session to [serial]'s DN row:
  /// dnDetail, batch, uom, serial context, and the qty cap. The child
  /// controller re-prefills its qty field afterwards.
  void retargetSheetToSerial(String serial) {
    final option = serialOptionsForSheet()
        .firstWhereOrNull((o) => o.serial == serial);
    if (option == null) return;
    _populateItemDetails(option.dnRow);
    bsMaxQty.value = option.remaining;
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  void setFilter(String filter) => itemFilter.value = filter;

  /// The filter in use: until one is picked, what is left of a draft. The tabs
  /// start with everything, as they always did.
  String get shownFilter => itemFilter.value.isNotEmpty
      ? itemFilter.value
      : layout.value != PackingSlipLayout.tabs &&
              packingSlip.value?.docstatus == 0 &&
              unpackedRows.isNotEmpty
          ? 'Pending'
          : 'All';

  /// Lays the open form out anew, wherever the choice was made.
  void useLayout(PackingSlipLayout picked) => layout.value = picked;

  // ---------------------------------------------------------------------------
  // Grouping & counting
  // ---------------------------------------------------------------------------

  Map<String, List<PackingSlipItem>> get groupedItems {
    if (packingSlip.value == null || packingSlip.value!.items.isEmpty) return {};
    return groupBy(packingSlip.value!.items,
        (PackingSlipItem item) => item.customInvoiceSerialNumber ?? '0');
  }

  List<String> get _allDnSerials {
    if (linkedDeliveryNote.value == null) return [];
    return linkedDeliveryNote.value!.items
        .map((i) => i.customInvoiceSerialNumber ?? '0')
        .toSet()
        .toList()
      ..sort((a, b) {
        final intA = int.tryParse(a) ?? 9999;
        final intB = int.tryParse(b) ?? 9999;
        return intA.compareTo(intB);
      });
  }

  String getPosItemName(String serial) {
    if (posUpload.value == null) return '';
    final int idx = int.tryParse(serial) ?? 0;
    final item =
        posUpload.value!.items.firstWhereOrNull((i) => i.idx == idx);
    return item?.itemName ?? '';
  }

  /// The Item Name of the POS Upload line [serial]; without that line, of its
  /// first Delivery Note row, else [orElse]. Rows without a serial ('0') have
  /// no name in common.
  String nameOfSerial(String serial, {String? orElse}) => serial == '0'
      ? ''
      : _filled(getPosItemName(serial)) ??
          _filled(getDnItemsForSerial(serial).firstOrNull?.itemName) ??
          orElse ??
          '';

  List<DeliveryNoteItem> getDnItemsForSerial(String serial) {
    if (linkedDeliveryNote.value == null) return [];
    return linkedDeliveryNote.value!.items
        .where((item) => (item.customInvoiceSerialNumber ?? '0') == serial)
        .toList();
  }

  double getTotalDnQtyForSerial(String serial) {
    if (linkedDeliveryNote.value == null) return 0.0;
    return linkedDeliveryNote.value!.items
        .where((item) => (item.customInvoiceSerialNumber ?? '0') == serial)
        .fold(0.0, (sum, item) => sum + item.qty);
  }

  double getPackedQtyForDnItem(String? dnDetail) {
    if (dnDetail == null) return 0.0;
    return _packedInOtherSlips(dnDetail) + _packedInThisSlip(dnDetail);
  }

  PackingSlipItem? getCurrentSlipItem(String? dnDetail) {
    if (dnDetail == null) return null;
    return packingSlip.value?.items
        .firstWhereOrNull((i) => i.dnDetail == dnDetail);
  }

  /// Packed on [serial] in all slips of the note: other slips by the Delivery
  /// Note row they pack, this one by its own rows.
  double getGlobalPackedQty(String serial) {
    var total = 0.0;
    for (final row in getDnItemsForSerial(serial)) {
      total += _packedInOtherSlips(row.name);
    }
    for (final i in packingSlip.value?.items ?? const <PackingSlipItem>[]) {
      if ((i.customInvoiceSerialNumber ?? '0') == serial) total += i.qty;
    }
    return total;
  }

  /// Packed on [serial] in all slips of the note, of the rows that share the
  /// POS Upload line's quantity with [itemGroup]: a belt's buckles have that
  /// quantity to themselves (see [PackingOverview.sharesLimit]).
  double packedQtyForLimit(
    String serial,
    String? itemGroup, {
    String? excludeSlipItemName,
  }) => getDnItemsForSerial(serial)
      .where((row) => PackingOverview.sharesLimit(row.itemGroup, itemGroup))
      .fold(
        0.0,
        (sum, row) =>
            sum +
            _packedInOtherSlips(row.name) +
            _packedInThisSlip(
              row.name,
              excludeSlipItemName: excludeSlipItemName,
            ),
      );

  int get allCount       => _allDnSerials.length;
  int get pendingCount   =>
      _allDnSerials.where((s) => getGlobalPackedQty(s) < getTotalDnQtyForSerial(s)).length;
  int get completedCount =>
      _allDnSerials.where((s) => getGlobalPackedQty(s) >= getTotalDnQtyForSerial(s)).length;

  List<String> get visibleGroupKeys {
    final serials = _allDnSerials;
    final filter  = shownFilter;
    if (filter == 'All') return serials;
    return serials.where((s) {
      final required = getTotalDnQtyForSerial(s);
      final packed   = getGlobalPackedQty(s);
      if (filter == 'Pending')   return packed < required;
      if (filter == 'Completed') return packed >= required;
      return true;
    }).toList();
  }

  double? getRequiredQty(String dnDetail) {
    if (linkedDeliveryNote.value == null) return null;
    return linkedDeliveryNote.value!.items
        .firstWhereOrNull((e) => e.name == dnDetail)
        ?.qty;
  }

  // ---------------------------------------------------------------------------
  // Optimistic-lock reload
  // ---------------------------------------------------------------------------

  @override
  Future<void> reloadDocument() async {
    await fetchDocument();
    GlobalSnackbar.success(message: 'Document reloaded successfully');
  }

  // ── Pre-scan header validation ──────────────────────────────────────────────

  /// Returns true when the header is in a valid state to process a scan.
  ///
  /// The linked Delivery Note must be loaded before any item can be resolved
  /// and added to the slip. Shows an error snackbar and returns false when
  /// the precondition is not met.
  ///
  /// Mirrors [StockEntryFormController._validateHeaderBeforeScan] and
  /// [DeliveryNoteFormController._validateHeaderBeforeScan].
  bool _validateHeaderBeforeScan() {
    if (linkedDeliveryNote.value == null) {
      GlobalSnackbar.error(message: 'Delivery Note not loaded yet.');
      return false;
    }
    return true;
  }

  // ── Scan result handlers ───────────────────────────────────────────────────

  /// Resolves a successful [ScanResult] to the matching [DeliveryNoteItem]
  /// and opens the add-item sheet.
  ///
  /// Mirrors [DeliveryNoteFormController._handleScanResult]: sets the EAN
  /// context field, then delegates to the sheet opener.
  /// Single responsibility: success-path routing after a resolved scan.
  Future<void> _handleScanResult(ScanResult result, _Scan scan) async {
    currentScannedEan = result.rawCode;
    final match = _findItemInDN(
      result.itemData!.itemCode,
      result.batchNo,
    );
    if (match != null) {
      _openSheetForAdd(match, scannedBatch: result.batchNo, scan: scan);
    } else {
      final code = result.itemData!.itemCode;
      final batch = result.batchNo;
      final dnItems = linkedDeliveryNote.value?.items ?? const [];
      // This predicate mirrors findScannedDnItem's code/batch filter (minus
      // skipRow/remainingQty), so a null match here means "matches existed but were all skipped".
      final hasAnyMatch = dnItems.any((i) =>
          i.itemCode == code && (batch == null || i.batchNo == batch));
      shakeTrigger.value++;
      if (hasAnyMatch) {
        GlobalSnackbar.error(
          message:
              'All serials for $code have mismatched Strap/Buckle quantities. '
              'Packing blocked until the Delivery Note is balanced.',
        );
      } else {
        GlobalSnackbar.error(
          message: 'Item $code not found in Delivery Note or Batch mismatch.',
        );
      }
    }
  }

  /// Says that [scan] was not packed, because a sheet is open.
  void _refuseScan(_Scan scan) {
    final code = scan.code;
    // One pull of the trigger can read both codes of a label, the item's and
    // the batch. One of them opened the sheet, so nothing is lost.
    final opener = isItemSheetOpen.value ? _sheetScan : null;
    if (opener != null &&
        opener.code != code &&
        (currentBatchNo ?? '').startsWith(code) &&
        scan.at.difference(opener.at).abs() < const Duration(seconds: 2)) {
      return;
    }
    shakeTrigger.value++;
    HapticFeedback.heavyImpact();
    AppNotification.overSheet(
      isItemSheetOpen.value
          ? 'Scan not added: $code. Finish $currentItemCode first, then scan '
              'it again.'
          : 'Scan not added: $code. Close this first, then scan it again.',
    );
  }

  /// Called when [ScanService] returns a failed or unresolvable result.
  /// Single responsibility: failure-path feedback.
  void _onScanFailed(ScanResult result) {
    shakeTrigger.value++;
    GlobalSnackbar.error(message: result.message ?? 'Scan failed');
  }

  /// Called when an exception is thrown during scan processing.
  /// Single responsibility: exception-path feedback.
  void _onScanError(Object e) {
    shakeTrigger.value++;
    GlobalSnackbar.failure(e, 'Scan failed');
  }

  // ── Orchestrator ────────────────────────────────────────────────────────────

  /// Processes a raw barcode string from DataWedge.
  ///
  /// Guard order mirrors [StockEntryFormController.scanBarcode]:
  ///   1. Sheet-open guard: the scan is refused, and the user is told.
  ///   2. Stale-document guard.
  ///   3. Empty-barcode guard.
  ///   4. Header-validity guard ([_validateHeaderBeforeScan]).
  ///
  /// Delegates barcode resolution to [ScanService.processScan] — the same
  /// path used by Stock Entry and Delivery Note — instead of manual string
  /// splitting. This ensures EAN/batch parsing rules are consistent across
  /// all form controllers.
  Future<void> scanBarcode(String barcode) async {
    // The item goes into the case that is being opened.
    if (_caseSwitch case final running?) {
      // Never into the case the user meant to leave.
      if (!await running || isClosed) return;
    }
    if (barcode.trim().isEmpty) return;
    final scan = (code: barcode.trim(), at: DateTime.now());
    if (_isSheetAlreadyOpen()) {
      _refuseScan(scan);
      return;
    }
    if (checkStaleAndBlock()) return;
    if (!_validateHeaderBeforeScan()) return;
    if (packingSlip.value case final slip? when slip.docstatus != 0) {
      shakeTrigger.value++;
      GlobalSnackbar.error(
        message: '$openCaseLabel is ${slip.status}. '
            'Open a draft case to pack this item.',
      );
      return;
    }

    final cleanBarcode = barcode.trim();
    isScanning.value = true;
    try {
      final result = await _scanService.processScan(cleanBarcode);
      // Which row has room depends on what the other slips hold.
      await _waitForOtherSlips();
      if (isClosed) return;
      if (_isSheetAlreadyOpen()) {
        // Another scan or a tap opened it while this one was looked up.
        _refuseScan(scan);
      } else if (result.isSuccess && result.itemData != null) {
        await _handleScanResult(result, scan);
      } else {
        _onScanFailed(result);
      }
    } catch (e) {
      _onScanError(e);
    } finally {
      isScanning.value = false;
      barcodeController.clear();
    }
  }

  /// Same item code can appear on multiple DN rows (one per invoice serial).
  /// Delegates to [findScannedDnItem] so a scan advances to the first row
  /// that still has qty remaining instead of always resolving to row #1.
  DeliveryNoteItem? _findItemInDN(String code, String? batch) {
    final dnItems = linkedDeliveryNote.value!.items;
    return findScannedDnItem(
      items:        dnItems,
      code:         code,
      batch:        batch,
      remainingQty: _calcRemainingQtyForDnItem,
      skipRow: (row) =>
          isPairedItemGroup(row.itemGroup) &&
          isSerialStrapBuckleUnbalanced(
              dnItems, row.customInvoiceSerialNumber ?? ''),
    );
  }

  // ── Serial badge predicate ─────────────────────────────────────────────────

  /// Returns true when the invoice-serial badge ([SharedInvoiceSerialNumberField])
  /// should be rendered in the item sheet.
  ///
  /// All four conditions must hold:
  ///   1. A POS Upload is loaded (the badge shows the POS qty cap).
  ///   2. [currentSerial] is non-null.
  ///   3. [currentSerial] is not empty.
  ///   4. [currentSerial] is not the sentinel value `'0'` (items with no
  ///      serial are stored as `'0'` by convention).
  bool _shouldShowSerialBadge() =>
      posUpload.value != null &&
          currentSerial != null &&
          currentSerial!.isNotEmpty &&
          currentSerial != '0';

  // ── Custom fields builder ──────────────────────────────────────────────────

  /// Builds the ordered list of custom field widgets for the item sheet.
  ///
  /// - [BatchDisplayTile] is shown when a batch number is present on the
  ///   current DN item — it is read-only, displaying the resolved batch.
  /// - [SharedInvoiceSerialNumberField] is shown only when
  ///   [_shouldShowSerialBadge] passes, providing the POS qty cap badge.
  ///
  /// Single responsibility: custom field composition. Widget identity and
  /// conditional inclusion rules are owned here; [_openItemSheet] receives
  /// a ready-made list.
  List<Widget> _buildItemSheetCustomFields(
      PackingSlipItemFormController child,
      ) {
    final fields = <Widget>[];

    // Reactive: re-targeting the sheet to another serial's DN row can change
    // (or clear) the batch — the tile follows bsBatchNo.
    fields.add(Obx(() {
      final batch = bsBatchNo.value;
      if (batch == null || batch.isEmpty) return const SizedBox.shrink();
      return BatchDisplayTile(batchNo: batch);
    }));

    if (_shouldShowSerialBadge()) {
      final serial = currentSerial!;
      fields.add(
        SharedInvoiceSerialNumberField(
          c:           child,
          accentColor: Colors.teal,
          label:       'Invoice Serial No',
          hint:        serial,
          // Read the live selection — the open-time serial is only the
          // fallback before anything is selected.
          posItemQtyOverride: () =>
              posQtyCapForSerial(child.selectedSerial.value ?? serial),
        ),
      );
    }

    return fields;
  }

  // ── Sheet presentation ─────────────────────────────────────────────────────

  /// Presents the [UniversalItemFormSheet] inside a [DraggableScrollableSheet]
  /// and awaits its dismissal.
  ///
  /// Single responsibility: sheet widget construction and bottom-sheet
  /// presentation. Receives all variable inputs as parameters so the
  /// function is free of direct state reads.
  Future<void> _presentItemSheet(
      PackingSlipItemFormController child,
      List<Widget> customFields,
      ) =>
      Get.bottomSheet(
        DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize:     0.4,
          maxChildSize:     0.95,
          expand:           false,
          builder: (context, sc) => UniversalItemFormSheet(
            key:              ValueKey(child.editingItemName.value ?? 'new'),
            controller:       child,
            scrollController: sc,
            onSubmit:         () => addItem(),
            onScan:           null,
            isSaveEnabled:    packingSlip.value?.docstatus == 0,
            customFields:     customFields,
          ),
        ),
        isScrollControlled: true,
      );

  // ── Sheet teardown ─────────────────────────────────────────────────────────

  /// Resets the sheet-open flag and removes the child controller from the
  /// GetX registry.
  ///
  /// Always called after [_presentItemSheet] resolves, regardless of how the
  /// sheet was dismissed (user swipe, submit, or auto-submit).
  /// Single responsibility: post-sheet cleanup. Mirrors the teardown pattern
  /// in [StockEntryFormController._openItemSheet] and
  /// [DeliveryNoteFormController._openItemSheet].
  void _teardownItemSheet() {
    isItemSheetOpen.value = false;
    Get.delete<PackingSlipItemFormController>();
  }

  // ── Orchestrator ───────────────────────────────────────────────────────────

  Future<void> _openItemSheet(PackingSlipItemFormController child) async {
    isItemSheetOpen.value = true;
    final customFields = _buildItemSheetCustomFields(child);
    await _presentItemSheet(child, customFields);
    _teardownItemSheet();
  }

  // ── Sheet-open guard ───────────────────────────────────────────────────────

  /// Returns true when a bottom sheet is already open and a new one must
  /// not be presented.
  ///
  /// Checks both the reactive [isItemSheetOpen] flag (owned by this
  /// controller) and [Get.isBottomSheetOpen] (the GetX global sheet state)
  /// so that sheets opened outside this controller's lifecycle are also
  /// detected.
  ///
  /// Shared by [prepareSheetForAdd] and [editItem] — both must block when
  /// a sheet is already active.
  bool _isSheetAlreadyOpen() =>
      isItemSheetOpen.value || Get.isBottomSheetOpen == true;

  // ── Add-mode session state reset ───────────────────────────────────────────

  /// Resets all session-context fields to their add-mode defaults.
  ///
  /// - [itemFormKey] is recreated so the new sheet gets a clean form state.
  /// - [isEditing] is set false — this session is an add, not an edit.
  /// - [currentItemNameKey] is cleared — no existing item is being targeted.
  /// - Metadata shims are cleared — they carry no meaning for a new item.
  /// - [_populateItemDetails] copies DN item fields into the current-item
  ///   context fields consumed by [_openItemSheet] and [addItemWithQty].
  void _resetSessionForAdd(DeliveryNoteItem item) {
    itemFormKey        = GlobalKey<FormState>();
    isEditing.value    = false;
    currentItemNameKey = null;
    bsItemOwner.value      = null;
    _populateItemDetails(item);
  }

  // ── Remaining qty calculation ──────────────────────────────────────────────

  /// Calculates the quantity remaining to be packed for the given
  /// [DeliveryNoteItem] across the note's other packing slips and this one.
  ///
  /// Algorithm:
  ///   1. Take what the note's *other* slips hold ([_packedInOtherSlips]).
  ///   2. Sum qty from the current slip's items that reference [item.name].
  ///   3. Subtract the total packed from the DN line qty.
  ///   4. Clamp to zero — negative remaining is treated as fully packed.
  ///
  /// Single responsibility: packed-qty aggregation and cap derivation.
  /// Used by both [prepareSheetForAdd] (full line remaining) and
  /// [editItem] (line remaining excluding the item being edited).
  double _calcRemainingQtyForDnItem(DeliveryNoteItem dnItem, {String? excludeSlipItemName}) {
    final remaining = dnItem.qty -
        _packedInOtherSlips(dnItem.name) -
        _packedInThisSlip(dnItem.name, excludeSlipItemName: excludeSlipItemName);
    return remaining < 0 ? 0 : remaining;
  }

  // ── Sheet qty shim seeding ─────────────────────────────────────────────────

  /// Seeds the qty shim fields ([bsQtyController], [_initialQty], [bsMaxQty])
  /// for a sheet session and fires the validation listener.
  ///
  /// [maxQty] is the computed remaining capacity for the current line.
  /// [initialQty] defaults to [maxQty] for add-mode (pre-fill with the full
  /// remaining qty) but is the existing item qty for edit-mode.
  ///
  /// Single responsibility: qty shim initialisation. Keeps the three coupled
  /// assignments and the [_validateSheetShim] trigger in one place.
  void _seedSheetQty({required double maxQty, double? initialQty}) {
    bsMaxQty.value = maxQty;
  }

  // ── Child controller wiring ────────────────────────────────────────────────

  /// Creates, initialises, and wires the auto-submit callback for a new
  /// [PackingSlipItemFormController] in add mode.
  ///
  /// Single responsibility: child controller lifecycle setup for add path.
  /// Returns the ready-to-use child so [prepareSheetForAdd] can pass it
  /// directly to [_openItemSheet].
  PackingSlipItemFormController _wireChildForAdd(DeliveryNoteItem item) {
    final child = Get.put(PackingSlipItemFormController());
    child.initialise(
      parent:    this,
      itemCode:  item.itemCode,
      itemName:  item.itemName ?? '',
      itemGroup: item.itemGroup ?? '',
      variantOf: item.customVariantOf ?? '',
    );
    child.setupAutoSubmit(onValid: _onAutoSubmitValid);
    return child;
  }

  // ── Auto-submit callback ───────────────────────────────────────────────────

  /// Callback passed to [setupAutoSubmit] for both add and edit sheet sessions.
  ///
  /// Mirrors the auto-submit wiring pattern in [StockEntryFormController]
  /// (_wireAutoSubmit). The [isAddingItem] flag prevents concurrent submits
  /// during the debounce window.
  Future<void> _onAutoSubmitValid() async {
    isAddingItem.value = true;
    await Future.delayed(const Duration(milliseconds: 500));
    await addItem();
    isAddingItem.value = false;
  }

  /// Why [item] cannot be added: its DN row has nothing left to pack.
  String _fullyPackedMessage(DeliveryNoteItem item) {
    final serial = item.customInvoiceSerialNumber ?? '';
    final row = serial.isEmpty || serial == '0'
        ? item.itemCode
        : '${item.itemCode} (Serial #$serial)';
    final others = _packedInOtherSlips(item.name);
    final where = others <= 0
        ? ''
        : others >= item.qty
            ? ' in other Packing Slips'
            : ', ${SerialFieldMixin.fmtQty(others)} of them in other '
                'Packing Slips';
    return '$row: all ${SerialFieldMixin.fmtQty(item.qty)} are already '
        'packed$where.';
  }

  // ── Orchestrator ───────────────────────────────────────────────────────────

  /// A tap on a Delivery Note row that is not in this slip.
  Future<void> prepareSheetForAdd(DeliveryNoteItem item) async {
    if (_isSheetAlreadyOpen() || switchingTo.value != null) return;
    if (otherSlips.value == OtherSlipsState.loading &&
        !await _waitOnRow(item.name)) {
      return;
    }
    _openSheetForAdd(item);
  }

  /// The scan that opened the item sheet; null after a tap.
  _Scan? _sheetScan;

  /// Whether [recentlyPackedDnDetail] came from a scan, not from a tap on its
  /// row. After a scan the form brings the row into view.
  bool packedByScan = false;

  /// Delivery Note rows packed since the case was opened, the last one last.
  final _packedHere = <String>[];

  /// The rows of the case: what was packed since it was opened, last one
  /// first, then the others by invoice serial, the order the slip has.
  List<PackingSlipItem> get rowsLastPackedFirst {
    final items = packingSlip.value?.items ?? const <PackingSlipItem>[];
    return [
      for (final dnDetail in _packedHere.reversed)
        ...items.where((it) => it.dnDetail == dnDetail),
      ...items.where((it) => !_packedHere.contains(it.dnDetail)),
    ];
  }

  /// [rowsLastPackedFirst] by invoice serial ('0' for none): the serial packed
  /// last is on top with all the case holds of it.
  Map<String, List<PackingSlipItem>> get caseBySerial =>
      groupBy(rowsLastPackedFirst, (item) {
        final serial = item.customInvoiceSerialNumber ?? '';
        return serial.isEmpty ? '0' : serial;
      });

  void _openSheetForAdd(
    DeliveryNoteItem item, {
    String? scannedBatch,
    _Scan? scan,
  }) {
    if (_isSheetAlreadyOpen()) return;
    // Strap/Buckle gate: refuse to open the sheet for a paired item on an
    // unbalanced serial (covers the Items-tab tap-to-add path, which seeds the
    // serial directly and so bypasses the dropdown/scan navigation gates).
    final serial = item.customInvoiceSerialNumber ?? '';
    if (isStrapBuckleBlocked(item.itemGroup, serial)) {
      shakeTrigger.value++;
      GlobalSnackbar.error(message: strapBuckleBlockMessage(serial));
      return;
    }
    // A scan lands here only when every matching row is full (see
    // findScannedDnItem); a tap can also pick a row other slips have packed.
    final remaining = _calcRemainingQtyForDnItem(item);
    if (remaining <= 0) {
      shakeTrigger.value++;
      GlobalSnackbar.error(message: _fullyPackedMessage(item));
      return;
    }
    currentScannedBatch = scannedBatch;
    _sheetScan = scan;
    _resetSessionForAdd(item);
    _seedSheetQty(maxQty: remaining);
    final child = _wireChildForAdd(item);
    _openItemSheet(child);
  }

  // ── Edit-mode loading flags ────────────────────────────────────────────────

  /// Sets the loading-indicator flags while the edit sheet is being prepared.
  ///
  /// Called before async DN resolution so the UI can show a per-item spinner
  /// immediately. Mirrors the flag pattern in
  /// [DeliveryNoteFormController.editItem].
  void _beginItemEditLoading(String? itemName) {
    isLoadingItemEdit.value  = true;
    loadingForItemName.value = itemName;
  }

  /// Clears the loading-indicator flags after the edit sheet has opened
  /// (or after an early return due to a missing DN item).
  ///
  /// Always called in a [finally] block so flags are reset regardless of
  /// how the preparation path exits.
  void _endItemEditLoading() {
    isLoadingItemEdit.value  = false;
    loadingForItemName.value = null;
  }

  // ── DN item resolution ─────────────────────────────────────────────────────

  /// Resolves the [DeliveryNoteItem] that backs the given [PackingSlipItem].
  ///
  /// Returns null when the linked Delivery Note is not loaded or when no
  /// DN item matches [slipItem.dnDetail]. The caller must treat null as a
  /// non-recoverable early-exit condition — the sheet cannot be opened
  /// without a backing DN item.
  DeliveryNoteItem? _resolveDnItemForSlipItem(PackingSlipItem slipItem) =>
      linkedDeliveryNote.value?.items
          .firstWhereOrNull((d) => d.name == slipItem.dnDetail);

  static String? _filled(String? text) =>
      (text ?? '').isEmpty ? null : text;

  /// Variant Of of [item]; from its Delivery Note row until the server has
  /// filled it in.
  String variantOf(PackingSlipItem item) =>
      _filled(item.customVariantOf) ??
      _resolveDnItemForSlipItem(item)?.customVariantOf ??
      '';

  /// Item Group of [item]. A Packing Slip row has no such field on the
  /// server, its Delivery Note row does.
  String itemGroupOf(PackingSlipItem item) =>
      _filled(item.itemGroup) ??
      _resolveDnItemForSlipItem(item)?.itemGroup ??
      '';

  /// UOM of [item]'s quantity; the server leaves it out of a slip's rows.
  String uomOf(PackingSlipItem item) =>
      _filled(item.uom) ?? _resolveDnItemForSlipItem(item)?.uom ?? '';

  /// URL of the Item Image of [item], null for none. Until the Item is read,
  /// or when it may not be, the image its Delivery Note row was made with.
  String? itemImageOf(PackingSlipItem item) => itemImageUrl(
        _apiProvider.baseUrl,
        _filled(_itemImages[item.itemCode]) ??
            _resolveDnItemForSlipItem(item)?.image,
      );

  // ── Edit-mode session state reset ──────────────────────────────────────────

  /// Resets all session-context fields to their edit-mode values.
  ///
  /// - [itemFormKey] is recreated so the sheet gets a clean form state.
  /// - [isEditing] is set true — this session targets an existing item.
  /// - [currentItemNameKey] is set to the slip item's name so
  ///   [addItemWithQty] can locate the correct list entry.
  /// - Metadata shims are populated from the existing item so they are
  ///   preserved on the round-trip through [addItemWithQty].
  /// - [_populateItemDetails] copies DN item fields into the current-item
  ///   context fields consumed by [_openItemSheet].
  void _resetSessionForEdit(PackingSlipItem slipItem, DeliveryNoteItem dnItem) {
    itemFormKey        = GlobalKey<FormState>();
    isEditing.value    = true;
    currentItemNameKey = slipItem.name;
    bsItemOwner.value      = slipItem.owner;
    _populateItemDetails(dnItem);
  }

  // ── Child controller wiring (edit) ─────────────────────────────────────────

  /// Creates, initialises, and wires the auto-submit callback for a new
  /// [PackingSlipItemFormController] in edit mode.
  ///
  /// Passes [editingItem] to [child.initialise] so the child controller can
  /// pre-populate its fields from the existing slip item.
  /// Single responsibility: child controller lifecycle setup for edit path.
  PackingSlipItemFormController _wireChildForEdit(
      DeliveryNoteItem dnItem,
      PackingSlipItem  slipItem,
      ) {
    final child = Get.put(PackingSlipItemFormController());
    child.initialise(
      parent:      this,
      itemCode:    dnItem.itemCode,
      itemName:    dnItem.itemName ?? '',
      itemGroup:   dnItem.itemGroup ?? '',
      variantOf:   dnItem.customVariantOf ?? '',
      editingItem: slipItem,
    );
    child.setupAutoSubmit(onValid: _onAutoSubmitValid);
    return child;
  }

  // ── Orchestrator ───────────────────────────────────────────────────────────

  Future<void> editItem(PackingSlipItem item) async {
    if (_isSheetAlreadyOpen() || switchingTo.value != null) return;
    if (otherSlips.value == OtherSlipsState.loading) {
      if (!await _waitOnRow(item.dnDetail) || _isSheetAlreadyOpen()) return;
      // The slip may have been saved or reloaded meanwhile.
      final current = packingSlip.value?.items
          .firstWhereOrNull((i) => _isRow(i, item.name, item.dnDetail));
      if (current == null) return;
      item = current;
    }
    _beginItemEditLoading(item.name);
    try {
      final dnItem = _resolveDnItemForSlipItem(item);
      if (dnItem == null) return;
      _resetSessionForEdit(item, dnItem);
      currentScannedBatch = null;
      _sheetScan = null;
      final remaining = _calcRemainingQtyForDnItem(
        dnItem,
        excludeSlipItemName: item.name,
      );
      _seedSheetQty(maxQty: remaining, initialQty: item.qty);
      final child = _wireChildForEdit(dnItem, item);
      _openItemSheet(child);
    } finally {
      _endItemEditLoading();
    }
  }

  // ---------------------------------------------------------------------------
  // Delete
  // ---------------------------------------------------------------------------

  void deleteItem(PackingSlipItem item) {
    if (isItemSheetOpen.value) {
      if (Get.isBottomSheetOpen == true) Get.back();
    }
    GlobalDialog.showConfirmation(
      title:   'Remove Item?',
      message: 'Are you sure you want to remove ${item.itemCode} from this package?',
      onConfirm: () async {
        final items = packingSlip.value?.items.toList() ?? [];
        items.removeWhere((i) => _isRow(i, item.name, item.dnDetail));
        _saveMessage = null;
        packingSlip.value = packingSlip.value?.copyWith(items: items);
        _checkForChanges();
        GlobalSnackbar.success(message: 'Item removed');
        if (isDirty.value) await saveDocument();
      },
    );
  }

  void _populateItemDetails(DeliveryNoteItem item) {
    currentItemDnDetail  = item.name;
    currentItemCode      = item.itemCode;
    currentItemName      = item.itemName;
    currentBatchNo       = item.batchNo;
    bsBatchNo.value      = item.batchNo;
    currentUom           = item.uom;
    currentSerial        = item.customInvoiceSerialNumber;
    currentItemGroup     = item.itemGroup;
    currentNetWeight     = 0.0;
    currentWeightUom     = 0.0;
  }

  // ── Strap/Buckle balance gate (commit-level) ───────────────────────────────
  //
  // Authoritative block shared by every Packing Slip entry point. The serial
  // dropdown disables blocked serials and scan skips them, but those are
  // navigation gates only — the tap-to-add path opens the sheet pre-seeded to a
  // serial, so the actual commit must be gated here too (defense in depth).

  /// True when packing [itemGroup] on [serial] is blocked by the Strap/Buckle
  /// balance rule for the currently linked Delivery Note.
  bool isStrapBuckleBlocked(String? itemGroup, String? serial) =>
      isPackBlockedByBalance(
          linkedDeliveryNote.value?.items ?? const [], itemGroup, serial);

  /// User-facing block message naming the offending Strap/Buckle figures.
  String strapBuckleBlockMessage(String serial) {
    final q = strapBuckleQtyFor(
        linkedDeliveryNote.value?.items ?? const [], serial);
    String f(double v) =>
        v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
    return 'Serial #$serial: Straps (${f(q.strap)}) ≠ Buckles (${f(q.buckle)}). '
        'Packing blocked until the Delivery Note is balanced.';
  }

  /// E1 fix: PackingSlipItemFormController.adjustQty takes int, but delta
  /// arrives here as double from the stepper.  Cast at the call site.
  void adjustQty(double delta) {
    if (isItemSheetOpen.value) {
      Get.find<PackingSlipItemFormController>().adjustQty(delta.toInt());
    }
  }

  /// Whether [item] is the row called [name]. A row that is not saved yet has
  /// no name, and gets one while its sheet or dialog is open; until then its
  /// Delivery Note row, of which a slip has one row, tells it from the others.
  static bool _isRow(PackingSlipItem item, String name, String? dnDetail) =>
      name.isEmpty ? item.dnDetail == dnDetail : item.name == name;

  // ── Item list mutations ────────────────────────────────────────────────────

  /// Replaces the qty on the [PackingSlipItem] identified by [nameKey].
  ///
  /// All other fields are preserved from the existing item — only [qty] is
  /// written. This is the edit-path mutation, equivalent to
  /// [StockEntryFormController.updateItem] and
  /// [DeliveryNoteFormController.updateItem].
  ///
  /// Returns silently if no item with [nameKey] exists in the current list.
  void updateItem(String nameKey, double qty) {
    final items = packingSlip.value?.items.toList() ?? [];
    final index = items.indexWhere(
      (i) => _isRow(i, nameKey, currentItemDnDetail),
    );
    if (index == -1) return;

    final existing = items[index];
    items[index] = PackingSlipItem(
      name:       existing.name,
      dnDetail:   existing.dnDetail,
      itemCode:   existing.itemCode,
      itemName:   existing.itemName,
      qty:        qty,
      uom:        existing.uom,
      batchNo:    existing.batchNo,
      netWeight:  existing.netWeight,
      weightUom:  existing.weightUom,
      customInvoiceSerialNumber: existing.customInvoiceSerialNumber,
      customVariantOf:           existing.customVariantOf,
      customCountryOfOrigin:     existing.customCountryOfOrigin,
      creation:   existing.creation,
      owner:      existing.owner,
      modified:   existing.modified,
      modifiedBy: existing.modifiedBy,
    );
    packingSlip.value = packingSlip.value?.copyWith(items: items);
  }

  /// Accumulates [qty] into an existing [PackingSlipItem] whose [dnDetail]
  /// matches [currentItemDnDetail].
  ///
  /// PS-specific: multiple scans of the same DN line accumulate into one
  /// row rather than creating duplicate rows. SE and DN do not have this
  /// path — they always create unique rows.
  ///
  /// Returns silently if no matching row is found (caller must fall through
  /// to [_addItemToList]).
  bool _mergeItemQty(List<PackingSlipItem> items, double qty) {
    final index = items.indexWhere((i) => i.dnDetail == currentItemDnDetail);
    if (index == -1) return false;

    final existing = items[index];
    items[index] = PackingSlipItem(
      name:       existing.name,
      dnDetail:   existing.dnDetail,
      itemCode:   existing.itemCode,
      itemName:   existing.itemName,
      qty:        existing.qty + qty,
      uom:        existing.uom,
      batchNo:    existing.batchNo,
      netWeight:  existing.netWeight,
      weightUom:  existing.weightUom,
      customInvoiceSerialNumber: existing.customInvoiceSerialNumber,
      customVariantOf:           existing.customVariantOf,
      customCountryOfOrigin:     existing.customCountryOfOrigin,
      creation:   existing.creation,
      owner:      existing.owner,
      modified:   existing.modified,
      modifiedBy: existing.modifiedBy,
    );
    return true;
  }

  /// Appends a brand-new [PackingSlipItem] to [items] built from the current
  /// session context fields.
  ///
  /// Equivalent to [StockEntryFormController._addItemToList] and
  /// [DeliveryNoteFormController._addItemToList]: constructs the item from
  /// the controller's context state and appends it to the list.
  void _addItemToList(List<PackingSlipItem> items, double qty) {
    items.add(PackingSlipItem(
      name:        '',
      dnDetail:    currentItemDnDetail!,
      itemCode:    currentItemCode!,
      itemName:    currentItemName ?? '',
      qty:         qty,
      uom:         currentUom ?? '',
      batchNo:     currentBatchNo ?? '',
      netWeight:   0.0,
      weightUom:   0.0,
      customInvoiceSerialNumber: currentSerial,
      customVariantOf:           null,
      customCountryOfOrigin:     null,
      creation:    DateTime.now().toString(),
      owner:       bsItemOwner.value,
      modified:    null,
      modifiedBy:  null,
    ));
  }

  // ── Post-commit persistence ────────────────────────────────────────────────

  /// Applies [items] to the packing slip, checks for changes, and triggers
  /// a background save when the document is dirty.
  ///
  /// Deferred to the next frame so the sheet's exit animation fully unmounts
  /// [SharedQtyField] (and its [TextEditingController]) before the Obx
  /// rebuild fires. Without this deferral, [_AnimatedState.didUpdateWidget]
  /// calls addListener on an already-disposed controller → crash.
  ///
  /// Mirrors the deferred-save pattern used in
  /// [StockEntryFormController.addItem].
  ///
  /// [message] tells the user what was done, once it is saved.
  void _applyAndPersist(List<PackingSlipItem> items, String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      packingSlip.value = packingSlip.value?.copyWith(items: items);
      _checkForChanges();
      if (!isDirty.value) return;
      _saveMessage = message;
      await saveDocument();
    });
  }

  // ── Orchestrators ──────────────────────────────────────────────────────────

  /// Commits the given [qty] to the packing slip item list.
  ///
  /// Three paths — edit, add-merge, add-create — are each delegated to a
  /// single-responsibility mutation function.
  ///
  /// Mirrors the structural split of [StockEntryFormController.updateItem]
  /// (edit path) and [StockEntryFormController._addItemToList] (add path).
  Future<void> addItemWithQty(double qty) async {
    if (qty <= 0) return;

    if (isEditing.value && currentItemNameKey != null) {
      updateItem(currentItemNameKey!, qty);
      Get.key.currentState?.pop();
      _flashRecentlyPacked(currentItemDnDetail);
      _applyAndPersist(
        packingSlip.value?.items.toList() ?? [],
        '$currentItemCode in $openCaseLabel is now ${_qtyWithUom(qty)}',
      );
      return;
    }

    // Backstop: never create a paired-item row on an unbalanced serial, even if
    // a future entry path reaches here without the proactive open-time guard.
    if (isStrapBuckleBlocked(currentItemGroup, currentSerial)) {
      shakeTrigger.value++;
      GlobalSnackbar.error(
          message: strapBuckleBlockMessage(currentSerial ?? ''));
      Get.key.currentState?.pop();
      return;
    }

    final items = packingSlip.value?.items.toList() ?? [];
    final merged = _mergeItemQty(items, qty);
    if (!merged) _addItemToList(items, qty);
    Get.key.currentState?.pop();
    _flashRecentlyPacked(currentItemDnDetail);
    _applyAndPersist(
      items,
      '${_qtyWithUom(qty)} of $currentItemCode added to $openCaseLabel',
    );
  }

  /// What the next successful save tells the user, instead of only 'Saved'.
  String? _saveMessage;

  String _qtyWithUom(double qty) =>
      '${SerialFieldMixin.fmtQty(qty)} ${currentUom ?? ''}'.trim();

  /// Highlights the checklist row for [dnDetail] briefly after a successful
  /// pack, then clears it — unless a newer pack has already replaced it.
  /// Mirrors [DeliveryNoteFormController.addItem]'s flash-then-fade guard.
  void _flashRecentlyPacked(String? dnDetail) {
    if (dnDetail == null) return;
    packedByScan = _sheetScan != null;
    if (packedByScan || !isEditing.value) {
      _packedHere
        ..remove(dnDetail)
        ..add(dnDetail);
    }
    recentlyPackedDnDetail.value = dnDetail;
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (recentlyPackedDnDetail.value == dnDetail) {
        recentlyPackedDnDetail.value = '';
      }
    });
  }

  /// Entry point called by the sheet's submit button and auto-submit.
  ///
  /// Parses the qty from [bsQtyController], pops the sheet on zero-qty,
  /// then delegates to [addItemWithQty].
  ///
  /// Mirrors [StockEntryFormController.addItem] as the thin coordinator
  /// that reads form state and hands off to the mutation layer.
  Future<void> addItem() async {
    // Read qty from the child controller's field — that is what the user typed into.
    final child = Get.find<PackingSlipItemFormController>();
    final qty = double.tryParse(child.qtyController.text) ?? 0.0;
    if (qty <= 0) {
      Get.key.currentState?.pop();
      return;
    }
    // The limit may have dropped since the button was pressed: the other slips
    // are read again while the sheet is open.
    if (qty > (bsMaxQty.value ?? double.infinity)) {
      child.validateSheet();
      return;
    }
    await addItemWithQty(qty);
  }

  // ---------------------------------------------------------------------------
  // deleteCurrentItem — called by child.deleteCurrentItem()
  // ---------------------------------------------------------------------------

  Future<void> deleteCurrentItem() async {
    if (currentItemNameKey == null) return;
    GlobalDialog.showConfirmation(
      title:       'Remove Item?',
      message:     'Are you sure you want to remove this item from the package?',
      confirmText: 'Remove',
      onConfirm: () async {
        if (Get.isBottomSheetOpen == true) Get.key.currentState?.pop();
        // Defer state mutation to the next frame so the sheet's exit animation
        // fully unmounts SharedQtyField (and its TextEditingController) before
        // the Obx rebuild fires. Mutating packingSlip.value on the same call
        // stack as pop() causes _AnimatedState.didUpdateWidget to call
        // addListener on the already-disposed TextEditingController → crash.
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final items = packingSlip.value?.items.toList() ?? [];
          items.removeWhere(
            (i) => _isRow(i, currentItemNameKey!, currentItemDnDetail),
          );
          _saveMessage = null;
          packingSlip.value = packingSlip.value?.copyWith(items: items);
          _checkForChanges();
          if (isDirty.value) await saveDocument();
        });
      },
    );
  }

  // ── Item payload serialisation helper ──────────────────────────────────────

  /// Serialises a single [PackingSlipItem] into the API payload map.
  ///
  /// Only the fields the server accepts on create/update are included.
  /// The [name] field is conditionally included — new items (empty name)
  /// must not send a name, otherwise ERPNext treats the row as an update
  /// to a non-existent child row.
  ///
  /// Extracted as a named helper so [_buildItemsPayload] is free of
  /// per-field construction logic. Mirrors SE's [_stripLocalName] and
  /// item-field helpers inside [_buildItemsPayload].
  Map<String, dynamic> _serialiseItem(PackingSlipItem item) {
    final json = <String, dynamic>{
      'item_code':                    item.itemCode,
      'qty':                          item.qty,
      'dn_detail':                    item.dnDetail,
      'custom_invoice_serial_number': item.customInvoiceSerialNumber,
    };
    if (item.name.isNotEmpty) json['name'] = item.name;
    return json;
  }

  // ── Payload builders ───────────────────────────────────────────────────────

  /// Builds the document-level (header) fields for the save payload.
  ///
  /// Does not include the items array — that is composed separately by
  /// [_buildItemsPayload] and merged by the orchestrator. Mirrors
  /// [StockEntryFormController._buildHeaderPayload].
  Map<String, dynamic> _buildHeaderPayload() => {
    'delivery_note': packingSlip.value!.deliveryNote,
    'from_case_no':  packingSlip.value!.fromCaseNo,
    'to_case_no':    packingSlip.value!.toCaseNo,
    'custom_po_no':  packingSlip.value!.customPoNo,
    'modified':      packingSlip.value?.modified,
  };

  /// Builds the items array for the save payload.
  ///
  /// Delegates per-item serialisation to [_serialiseItem] so this function
  /// owns only the mapping concern, not the per-field construction detail.
  /// Mirrors [StockEntryFormController._buildItemsPayload].
  List<Map<String, dynamic>> _buildItemsPayload() =>
      (packingSlip.value?.items ?? []).map(_serialiseItem).toList();

  /// Saves the server has answered, and the `modified` each left.
  int _saves = 0;
  final _ownSaves = <String>{};

  /// Shows [saved], the server's answer to [sent]. Rows that changed while it
  /// was on its way are kept, and the slip stays dirty for the next save.
  void _takeSaved(PackingSlip saved, PackingSlip? sent) {
    final now = packingSlip.value;
    _saves++;
    _ownSaves.add(saved.modified);
    if (currentItemNameKey == '') {
      // The sheet of a row that has just got its name.
      currentItemNameKey = saved.items
              .firstWhereOrNull((it) => it.dnDetail == currentItemDnDetail)
              ?.name ??
          '';
    }
    _updateOriginalState(saved);
    if (now == null || identical(now.items, sent?.items)) {
      packingSlip.value = saved;
      return;
    }
    final known = {for (final item in now.items) item.name};
    packingSlip.value = saved.copyWith(
      items: [
        for (final item in now.items)
          // A row this save has just created: the next one must not add it
          // again.
          item.name.isNotEmpty
              ? item
              : item.copyWith(
                  name: saved.items
                      .firstWhereOrNull(
                        (it) =>
                            it.dnDetail == item.dnDetail &&
                            !known.contains(it.name),
                      )
                      ?.name,
                ),
      ],
    );
    _checkForChanges();
  }

  // ── Create / update document calls ─────────────────────────────────────────

  /// Calls the create-document API, applies the returned document to state,
  /// transitions [mode] to `'edit'`, and shows the creation snackbar.
  ///
  /// Single responsibility: the create path and its post-save state
  /// mutations. Mirrors [StockEntryFormController._createDocument].
  Future<void> _createDocument(
    Map<String, dynamic> data,
    String? message,
  ) async {
    final sent = packingSlip.value;
    final response =
    await _apiProvider.createDocument('Packing Slip', data);
    if (response.statusCode == 200 && response.data['data'] != null) {
      final saved = PackingSlip.fromJson(response.data['data']);
      _takeSaved(saved, sent);
      name = saved.name;
      mode = 'edit';
      PackingSlipProvider.notifyChanged(saved.deliveryNote);
      await startRealtimeSyncAfterCreate();
      GlobalSnackbar.success(
        message: message ?? 'Packing Slip Created: ${saved.name}',
      );
      _setSaveResult(SaveResult.success);
    } else {
      GlobalSnackbar.error(message: 'Failed to save Packing Slip');
      _setSaveResult(SaveResult.error);
    }
  }

  /// Calls the update-document API, applies the returned document to state,
  /// and shows the save snackbar.
  ///
  /// Single responsibility: the update path and its post-save state
  /// mutations. Mirrors [StockEntryFormController._updateDocument].
  Future<void> _updateDocument(
    Map<String, dynamic> data,
    String? message,
  ) async {
    final asked = name;
    final sent = packingSlip.value;
    final response =
    await _apiProvider.updateDocument('Packing Slip', asked, data);
    if (response.statusCode == 200 && response.data['data'] != null) {
      final saved = PackingSlip.fromJson(response.data['data']);
      if (asked != name) {
        // Another case was opened meanwhile.
        PackingSlipProvider.notifyChanged(saved.deliveryNote);
        return;
      }
      _takeSaved(saved, sent);
      PackingSlipProvider.notifyChanged(saved.deliveryNote);
      GlobalSnackbar.success(message: message ?? 'Packing Slip Saved');
      _setSaveResult(SaveResult.success);
    } else {
      GlobalSnackbar.error(message: 'Failed to save Packing Slip');
      _setSaveResult(SaveResult.error);
    }
  }

  // ── Error handler ──────────────────────────────────────────────────────────

  /// Handles exceptions thrown during [saveDocument].
  ///
  /// Priority:
  ///   1. Version-conflict (TimestampMismatchError / 409) → stale-doc dialog.
  ///   2. Anything else → snackbar with the server's reason.
  void _handleSaveError(Object e) {
    _setSaveResult(SaveResult.error);
    if (handleVersionConflict(e)) return;
    GlobalSnackbar.failure(e, 'Save failed');
  }

  // ── Orchestrator ───────────────────────────────────────────────────────────

  /// Persists the current packing slip to the server.
  ///
  /// Guard order mirrors [StockEntryFormController.saveDocument]:
  ///   1. Concurrent-save guard — a save in flight saves again when rows
  ///      changed meanwhile.
  ///   2. Dirty guard — skip if nothing has changed (except on new docs).
  ///   3. Stale-document guard — block if the document has been modified
  ///      externally since it was last fetched.
  ///
  /// Delegates payload construction to [_buildHeaderPayload] /
  /// [_buildItemsPayload], API calls to [_createDocument] / [_updateDocument],
  /// and error handling to [_handleSaveError]. The orchestrator contains no
  /// field access, no JSON construction, and no snackbar calls.
  @override
  Future<void> saveDocument() async {
    if (isSaving.value) return;
    final message = _saveMessage;
    _saveMessage = null;
    if (!isDirty.value && mode != 'new') return;
    if (checkStaleAndBlock()) return;

    isSaving.value = true;
    final items = packingSlip.value?.items;
    var saved = false;
    final data = _buildHeaderPayload()
      ..['items'] = _buildItemsPayload();
    try {
      if (mode == 'new') {
        await _createDocument(data, message);
      } else {
        await _updateDocument(data, message);
      }
      saved = saveResult.value == SaveResult.success;
    } catch (e) {
      _handleSaveError(e);
    } finally {
      isSaving.value = false;
    }
    // Rows packed while this save was on its way found it busy.
    if (saved &&
        isDirty.value &&
        !isClosed &&
        !identical(items, packingSlip.value?.items)) {
      await saveDocument();
    }
  }
}
