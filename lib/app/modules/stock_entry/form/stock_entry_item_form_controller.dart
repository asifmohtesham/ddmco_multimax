import 'dart:async';
import 'dart:developer';
// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:multimax/app/data/models/batch_wise_balance_row.dart';
import 'package:multimax/app/data/models/mr_item_row.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/shared/barcode_listener_mixin.dart';
import 'package:multimax/app/shared/item_sheet/barcode_aware_mixin.dart';
import 'package:multimax/app/shared/item_sheet/batch_age_rule.dart';
import 'package:multimax/app/shared/item_sheet/item_sheet_controller_base.dart';
import 'package:multimax/app/shared/item_sheet/serial_field_mixin.dart';
import 'package:multimax/app/shared/item_sheet/item_sheet_mixin_autofill_rack.dart';
import 'package:multimax/app/shared/item_sheet/dual_rack_delegate.dart';
import 'package:multimax/app/shared/item_sheet/rack_warehouse_rule.dart';
import 'package:multimax/app/shared/item_sheet/rack_picker_controller.dart';
import 'package:multimax/app/shared/item_sheet/rack_picker_result.dart';
import 'package:multimax/app/shared/item_sheet/rack_picker_sheet.dart';
import 'package:multimax/app/data/models/stock_entry_model.dart';
import 'package:multimax/app/modules/stock_entry/form/stock_entry_form_controller.dart';
import 'package:multimax/app/shared/item_sheet/serial_number_field_delegate.dart';
import 'package:multimax/app/shared/item_sheet/target_rack_suggestions.dart';
// docs only — tree-shaken at compile time; surfaces TEC rules in IDE hover

/// Item-level sheet controller for Stock Entry.
///
/// Commit 4 (compiler fix):
///   • resolvedWarehouse now reads selectedFromWarehouse.value.
///   • POS wiring re-done: availableSerialNos derives from
///     _parent.posUploadSerialOptions; serial ceiling reads
///     _parent.remainingQtyForSerial(selectedSerial.value).
///   • deleteCurrentItem delegates to _parent.deleteItem().
///   • submit() delegates to _parent.updateItem() / addItem()
///     with the correct signatures.
///   • autoFillRackController / onAutoFillRackSelected wired to the
///     dual-rack sourceRackController / validateDualRack per mixin docs.
///
/// Commit 5 (compiler fix):
///   • Add currentScannedEan String field (used by initialise() and
///     _openNewItemSheet in parent; not on base or any mixin).
///   • Remove redundant qtyInfoTooltip getter override — base RxnString is
///     the single source of truth; validateSheet() writes it correctly via
///     super.qtyInfoTooltip.value and SharedBatchField observes the same ref.
///   • Fix showError / showSuccess: use named `message:` param as required
///     by GlobalSnackbar.
///
/// Commit 7:
///   • validateSheet() now gates on isSourceRackValid for SE types that
///     require a source rack (Material Issue / Transfer / Transfer for Mfg).
///   • validateDualRack() clears rackError on success for both sides.
///
/// Commit 8:
///   • Implements [DualRackDelegate] — additive; no members change.
///     SharedDualRackSection now depends on the narrow interface rather than
///     this concrete class.
///
/// Commit 9 (build-2):
///   • Wires [RackFieldWithBrowseDelegate] picker flow: overrides
///     [canBrowseRacks], [browseRacks], and [handleRackPicked] with the
///     full SE-flavoured rack picker implementation so the shelves-icon
///     button in SharedRackField(editMode:true) becomes live for SE.
///   • fix: RackPickerResult now requires `availableQty`; pass 0.0 in the
///     onSelected callback — handleRackPicked calls validateRack() which
///     overwrites rackBalance with the live authoritative value before it
///     is ever read, so the 0.0 snapshot is never consumed.
///
/// Commit 6 (QtyFieldWithPlusMinusDelegate wiring):
///   • effectiveMaxQty overrides base default (double.infinity) with
///     min(batchBalance, rackBalance, posSerialCeiling, mrQty) — the same
///     multi-factor formula used in qtyInfoText/validateSheet, now surfaced
///     as the single authoritative ceiling.
///   • adjustQty clamps to effectiveMaxQty (was double.infinity).
///   • validateSheet writes isQtyValid.value and qtyError.value so
///     SharedQtyField can show an inline error beneath the field.
///   • docStatus seeded in _loadExistingItem (edit mode) and reset to 0
///     in initForNewItem so the ever() worker in
///     ItemSheetControllerBase.onInit correctly locks / unlocks isQtyReadOnly.
///
/// fix(docstatus): read from parent document, not item row.
///   StockEntryItem does not carry a docstatus field — docstatus belongs
///   to the parent StockEntry only.  _loadExistingItem now reads
///   _parent.stockEntry.value?.docstatus ?? 0.
///
/// Commit 5 (serial refactor):
///   • `with PosSerialMixin` replaced by `with SerialFieldMixin`.
///   • import of item_sheet_mixin_pos_serial.dart removed; serial_field_mixin
///     imported instead.
///   • posItemQtyForSerial() delegates to _parent.posQtyCapForSerial().
///   • sumQtyUsedForSerial() walks _parent.stockEntry.items to sum qty
///     for the given serial (all rows, including the row being edited —
///     savedQtyForRow() subtracts the edit-row's saved qty to avoid
///     double-counting).
///   • savedQtyForRow() returns the committed qty of the row being edited.
///   • validateSheet() calls computeLiveRemaining() from SerialFieldMixin
///     instead of the old hand-rolled liveRemaining assignment.
///
/// fix(se-item-form): defer dual-rack TEC disposal; remove stale listeners
///   on session reset.
///   • prepareForItem() now calls removeSheetListeners() before
///     addSheetListeners() (Rule 3 — tec_lifecycle_rules.dart) to prevent
///     listener accumulation across reused controller sessions.
///
/// fix(se-item-form): extend removeSheetListeners to cover dual-rack TECs
///   • Overrides removeSheetListeners() to also remove validateSheet
///     listeners from sourceRackController and targetRackController before
///     delegating to super.
///   • Ensures Rule 3 (tec_lifecycle_rules.dart) teardown in prepareForItem()
///     is complete for all TECs owned by this controller, not just the
///     base-class trio (batch/rack/qty).
///
/// fix(se-item-form): guard initForNewItem against post-disposal writes
///   • initForNewItem() now returns immediately when isClosed is true.
///   • Prevents "Cannot use a disposed controller" / "Cannot write to a
///     closed observable" crashes on racing async paths where the sheet
///     is dismissed before prepareForItem() completes.
///
/// fix(se-item-form): guard _loadExistingItem against post-disposal writes
///   • _loadExistingItem() now returns immediately when isClosed is true.
///   • Consistent with the initForNewItem guard (Commit B) and the
///     existing `if (!isClosed)` pattern in the postFrameCallbacks already
///     present in this same method.
///
/// refactor(se-item-form): override disposeControllers() + simplify onClose()
///   • disposeControllers() override disposes sourceRackController and
///     targetRackController via Future.delayed(400ms), matching the delay
///     used by the base class for its trio — all five TECs outlast the sheet
///     and keyboard-dismissal animations before disposal.
///   • onClose() simplified to `super.onClose()` — the base class handles
///     disposeControllers() with the correct 400ms deferral (Rule 1).
///
/// fix(se-item-form): drop inaccessible _resetSaveStateOnEdit refs
///   • _resetSaveStateOnEdit is file-private to item_sheet_controller_base.dart.
///     Dart file-privacy means it cannot be referenced by name from this file,
///     causing a compile error. Removed the two removeListener calls that
///     referenced it — they were no-ops anyway since addSheetListeners() never
///     wires _resetSaveStateOnEdit to sourceRackController / targetRackController.
class StockEntryItemFormController extends ItemSheetControllerBase
    with SerialFieldMixin, AutoFillRackMixin, BarcodeListenerMixin, BarcodeAwareMixin
    implements DualRackDelegate {

  // ── Parent back-reference ──────────────────────────────────────────────────────
  late StockEntryFormController _parent;

  StockEntryFormController get parent => _parent;

  // ── In-sheet scan context ───────────────────────────────────────────────
  String currentScannedEan = '';

  // ── BarcodeAwareMixin: handleScan override for deprecated batch labels ────
  /// Mirrors DeliveryNoteItemFormController.handleScan exactly.
  ///
  /// Routing priority:
  ///   1. Rack barcode   → applyRackScan (unchanged from mixin)
  ///   2. Current EAN-8 format ("{EAN}-{BatchID}") → raw is the full Batch No ✔
  ///   3. Deprecated SHIPMENT-* format / plain Batch ID → extract batch ID,
  ///      prepend currentScannedEan to form the full Batch No
  @override
  Future<void> handleScan(String raw) async {
    if (_submittingRow) return;
    // ── Rack-first gate ────────────────────────────────────────────────────
    // If first token is not an 8-digit EAN-8 and not "SHIPMENT", it is a rack
    // asset code. Route immediately — bypass all batch reconstruction.
    final firstToken = raw.split('-').first;
    final isEan8     = firstToken.length == 8 && int.tryParse(firstToken) != null;
    final isShipment = firstToken.toUpperCase() == 'SHIPMENT';

    if (!isEan8 && !isShipment && raw.contains('-')) {
      applyRackScan(raw);
      return;
    }

    // ── Batch paths ────────────────────────────────────────────────────────
    final (:ean, :batchId) = BarcodeListenerMixin.splitEanBatch(raw);

    if (ean.isNotEmpty) {
      // Current format: raw IS the full Batch No (e.g. "20003609-ESU").
      batchController.text = raw;
      await validateBatch(raw);
      return;
    }

    // Deprecated SHIPMENT-* or plain Batch ID: extract ID and prepend item EAN-8.
    final extractedId = _extractBatchId(raw);
    final fullBatchNo = currentScannedEan.isNotEmpty
        ? '$currentScannedEan-$extractedId'
        : extractedId;

    // Guard against {EAN}-{EAN} Batch No scan
    if (currentScannedEan == extractedId) {
      return;
    }

    batchController.text = fullBatchNo;
    await validateBatch(fullBatchNo);
  }

  /// Splits [raw] on '-', discards the literal token 'SHIPMENT' (any case),
  /// and discards tokens shorter than 3 characters.
  /// Returns the first surviving token, or [raw] unchanged when none survive.
  ///
  /// Examples:
  ///   'SHIPMENT-ESU'      → 'ESU'
  ///   'SHIPMENT-24-ESU'   → 'ESU'
  ///   'ESU'               → 'ESU'
  String _extractBatchId(String raw) {
    final candidates = raw
        .split('-')
        .where((p) => p.toUpperCase() != 'SHIPMENT' && p.length >= 3)
        .toList();
    return candidates.isNotEmpty ? candidates.first : raw;
  }

  // ── Abstract overrides ─────────────────────────────────────────────────
  /// Warehouse scope for balance lookups (rack balance, batch balance,
  /// pickers, rack-stock preload).
  ///
  /// Priority 1: warehouse resolved from the scanned source rack.
  /// Priority 2: the document-level default source warehouse.
  /// Mirrors ERPNext v15 row-precedence (row s_warehouse over parent
  /// from_warehouse) and the submit() cascade below.
  @override
  String? get resolvedWarehouse => sourceRackWarehouse.value;

  String? get resolvedTargetWarehouse => targetRackWarehouse.value;

  @override bool get requiresBatch => true;
  @override bool get requiresRack  => false;
  @override Color get accentColor  => Colors.purple;

  @override
  bool get isAddMode => editingItemName.value == null;

  // ── Oldest stock first (docs/batch_age_validation.md) ─────────────────────
  /// Issues and transfers for manufacture take stock out, so a batch is
  /// refused while an older batch of the item is still available. Receipts,
  /// plain transfers and the finished-good row of a Manufacture are exempt.
  @override
  bool get enforcesBatchAge =>
      _parent.enforcesBatchAge && !isOutputRow.value;

  @override
  String? get batchAgeOwnDoctype => 'Stock Entry';

  @override
  String? get batchAgeOwnDocName => _parent.batchAgeDocName;

  /// The batch this row was opened with; never refused on re-open.
  @override
  String? get batchAgeExemptBatch =>
      _editingItem != null && resolvedWarehouse == _originalSourceWarehouse
      ? editingOriginalBatch
      : null;

  /// This entry's other rows for the item (the row being edited is left out).
  @override
  List<BatchDraftLine> get batchAgeOwnLines => _parent.batchAgeLines(
        itemCode.value,
        excludeRowName: editingItemName.value,
      );

  // ── RackFieldWithBrowseDelegate: picker flow (Commit 9) ──────────────────

  /// Returns true when the picker preconditions are satisfied:
  ///   • itemCode is non-empty (item has been selected)
  ///   • resolvedWarehouse is non-null (source warehouse is known)
  @override
  bool get canBrowseRacks =>
      itemCode.value.isNotEmpty && resolvedWarehouse != null;

  // ── SourceRackDelegate: warehouse + change hook ────────────────────────────

  /// Resolved warehouse for the source-rack picker scope.
  ///
  /// Returns the parent SE's "from" warehouse so the [RackPickerController]
  /// is seeded with the correct warehouse filter on open.
  @override
  RxnString get sourceRackWarehouse =>
      itemSourceWarehouse.value != null ? itemSourceWarehouse : _parent.fromWarehouse;

  /// Called by [SharedSourceRackField] when the user edits the source-rack
  /// field directly (typed input).  Delegates to [validateDualRack] which
  /// handles balance fetch + [isSourceRackValid] state.
  @override
  Future<void> onSourceRackChanged(String rack) async =>
      validateDualRack(rack, true);

  // ── TargetRackDelegate: warehouse + change hook ────────────────────────────

  /// Resolved warehouse for the target-rack picker scope.
  ///
  /// Returns the parent SE's "to" warehouse so the [RackPickerController]
  /// for the target side is scoped to the correct destination warehouse.
  @override
  RxnString get targetRackWarehouse =>
      itemTargetWarehouse.value != null ? itemTargetWarehouse : _parent.toWarehouse;

  /// Called by [SharedTargetRackField] when the user edits the target-rack
  /// field directly (typed input).  Delegates to [validateDualRack] on the
  /// target side (isSource = false).
  @override
  Future<void> onTargetRackChanged(String rack) async =>
      validateDualRack(rack, false);

  /// Opens the rack picker sheet for the single-rack (non-dual) flow.
  ///
  /// Lifecycle mirrors [SharedDualRackSection._openRackPicker]:
  ///   1. Register a scoped [RackPickerController] with a timestamped tag.
  ///   2. Fire [RackPickerController.load] (non-blocking) with a snapshot
  ///      of [_rackStockMap] as fallbackMap.
  ///   3. Present [RackPickerSheet] via Get.bottomSheet.
  ///   4. Deferred-delete the controller in a post-frame callback.
  ///   5. Return [RackPickerResult] from the selected entry, or null.
  @override
  Future<RackPickerResult?> browseRacks() async {
    final tag = 'rack_picker_se_single_'
        '${DateTime.now().microsecondsSinceEpoch}';

    final ctrl = Get.put(RackPickerController(), tag: tag);

    unawaited(ctrl.load(
      itemCode:     itemCode.value,
      batchNo:      batchController.text.trim(),
      warehouse:    resolvedWarehouse ?? '',
      requestedQty: double.tryParse(qtyController.text) ?? 0.0,
      currentRack:  rackController.text.trim(),
      fallbackMap:  Map<String, double>.from(_rackStockMap),
    ));

    RackPickerResult? result;

    await Get.bottomSheet(
      RackPickerSheet(
        pickerTag:  tag,
        onSelected: (rack) {
          result = RackPickerResult(rackId: rack, availableQty: 0.0);
        },
      ),
      isScrollControlled: true,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.isRegistered<RackPickerController>(tag: tag)) {
        Get.delete<RackPickerController>(tag: tag);
      }
    });

    return result;
  }

  /// SE post-pick hook: writes the selected rack into [rackController] and
  /// fires [validateRack]. Declared explicitly so the @override annotation
  /// documents the intentional standard behaviour and future SE-specific
  /// post-pick logic can be added here without touching the base class.
  @override
  Future<void> handleRackPicked(RackPickerResult result) async {
    await validateDualRack(result.rackId, true, allowInitialization: true);
  }

  // ── Batch-wise history (for BatchPickerSheet) ──────────────────────────────
  final RxList<BatchWiseBalanceRow> _batchWiseHistory = <BatchWiseBalanceRow>[].obs;
  @override List<BatchWiseBalanceRow> get batchWiseHistory => _batchWiseHistory;

  final RxBool _isLoadingBatchHistory = false.obs;
  @override RxBool get isLoadingBatchHistory => _isLoadingBatchHistory;

  @override
  Future<void> fetchBatchWiseHistory() async {
    if (_isLoadingBatchHistory.value) return;
    _isLoadingBatchHistory.value = true;
    try {
      final rows = await ApiProvider().getBatchWiseBalance(
        itemCode:  itemCode.value,
        warehouse: resolvedWarehouse,
      );
      _batchWiseHistory.assignAll(
        rows.map((r) => BatchWiseBalanceRow.fromMap(r)).toList(),
      );
    } catch (e) {
      log('[SE-Item] fetchBatchWiseHistory error: $e', name: 'SE-Item');
    } finally {
      _isLoadingBatchHistory.value = false;
    }
  }

  // ── openBatchPicker override ───────────────────────────────────────────────
  @override
  Future<void> openBatchPicker() async {
    if (batchWiseHistory.isEmpty && !isLoadingBatchHistory.value) {
      unawaited(fetchBatchWiseHistory());
    }
    await super.openBatchPicker();
  }

  // ── SerialFieldMixin: availableSerialNos ───────────────────────────────────
  @override
  List<String> get availableSerialNos => _parent.posUploadSerialOptions;

  // ── SerialFieldMixin: rich dropdown row metadata ──────────────────────────
  /// Resolves serial → PosUploadItem and returns the full tile metadata.
  /// Falls back to null (index-badge only) when no POS Upload is loaded or
  /// when the serial has no matching item.
  @override
  SerialDropdownItem? posDropdownItemFor(String serial) {
    final upload = _parent.posUpload.value;
    if (upload == null) return null;

    final idx = int.tryParse(serial);
    if (idx == null) return null;

    final posItem = upload.items.firstWhereOrNull((i) => i.idx == idx);
    if (posItem == null) return null;

    final remaining =
        _parent.remainingQtyForSerial(
          serial,
          excludeItemName: editingItemName.value,
          itemGroup: itemGroup.value,
        );
    // Use remainingQtyForSerial (cap − scanned) so that isFull triggers
    // correctly when Qty = Used and Pending = 0.
    // posItemQtyForSerial returns only the cap; it does NOT subtract
    // already-scanned qty, so it can never produce 0 for a full serial.
    debugPrint(
      '[posDropdownItemFor] serial=$serial '
          'cap=${posItem.quantity} '
          'remaining=$remaining',
    );
    return SerialDropdownItem(
      serial:    serial,
      itemName:  posItem.itemName,
      qty:       posItem.quantity.toDouble(),
      remaining: remaining,
    );
  }

  // ── SerialFieldMixin: POS qty cap for a given serial ──────────────────────
  //
  // Returns the *raw* POS Upload qty cap (not reduced by scanned qty).
  // Used by the widget's cap badge to display the total allocation ceiling.
  // Do NOT use this for isFull calculation — use remainingQtyForSerial() instead.
  @override
  double posItemQtyForSerial(String serial) =>
      _parent.posQtyCapForSerial(serial);

  // ── SerialFieldMixin: sum of all committed rows for this serial ────────────
  //
  // Walks the parent SE's in-memory items list synchronously — no API call.
  // [excludeRowId] leaves out the row being edited.
  @override
  double sumQtyUsedForSerial(String serial, {String? excludeRowId}) {
    return _parent.scannedQtyForSerial(
      serial,
      excludeItemName: excludeRowId,
      itemGroup: itemGroup.value,
    );
  }

  // ── SerialFieldMixin: saved qty of the row being edited ───────────────────
  //
  // In edit mode, computeLiveRemaining adds this value back so the live
  // remaining reacts correctly to the user's current input rather than
  // double-counting the saved row qty that sumQtyUsedForSerial already
  // includes.
  @override
  double savedQtyForRow(String rowId) {
    return _parent.stockEntry.value?.items
            .firstWhereOrNull((i) => i.name == rowId)
            ?.qty ??
        0.0;
  }

  // ── AutoFillRackMixin hooks ────────────────────────────────────────────────
  @override
  TextEditingController get autoFillRackController => sourceRackController;

  @override
  void onAutoFillRackSelected(String rack) => validateDualRack(rack, true);

  @override
  Map<String, double> get rackStockMap => _rackStockMap;

  // ── Dual-rack state ──────────────────────────────────────────────────────────
  //
  // Rule 1 (tec_lifecycle_rules.dart): These TECs are disposed via
  // disposeControllers() using Future.delayed(400ms) — outlasting the
  // sheet exit animation and keyboard-dismissal animation.
  @override final TextEditingController sourceRackController = TextEditingController();
  @override final RxBool isSourceRackValid       = false.obs;
  @override final RxBool isValidatingSourceRack  = false.obs;

  @override final TextEditingController targetRackController = TextEditingController();
  @override final RxBool isTargetRackValid       = false.obs;
  @override final RxBool isValidatingTargetRack  = false.obs;

  @override final RxBool isLoadingRackBalance    = false.obs;

  @override final RxnString itemSourceWarehouse    = RxnString(null);
  @override final RxnString derivedSourceWarehouse = RxnString(null);
  @override final RxnString itemTargetWarehouse    = RxnString(null);
  @override final RxnString derivedTargetWarehouse = RxnString(null);

  final Map<String, double> _rackStockMap = {};

  // ── DualRackDelegate: parent warehouse accessors ─────────────────────────
  @override
  RxnString get selectedFromWarehouse => _parent.fromWarehouse;

  @override
  RxnString get selectedToWarehouse => _parent.toWarehouse;

  RxString get selectedStockEntryType => _parent.stockEntryType;

  final isCheckingSourceWarehouse = false.obs;
  final isCheckingTargetWarehouse = false.obs;
  final sourceRackVerdict = Rxn<RackPairVerdict>();
  final targetRackVerdict = Rxn<RackPairVerdict>();
  final targetRackError = ''.obs;

  // ── Suggested target racks ───────────────────────────────────────────────
  /// Racks holding the item in the target warehouse, largest balance first.
  /// The sheet drops the source rack and shows the first few.
  final targetRackSuggestions = <TargetRackSuggestion>[].obs;
  final isLoadingTargetSuggestions = false.obs;
  late final TargetRackSuggestionLoader _suggestionLoader =
      TargetRackSuggestionLoader(({
        required String itemCode,
        String? warehouse,
      }) => ApiProvider().getStockBalanceWithDimension(
        itemCode: itemCode,
        warehouse: warehouse,
      ));
  int _suggestionRequest = 0;
  var _sourceRequest = 0;
  var _targetRequest = 0;
  var _sourcePinned = false;
  var _targetPinned = false;
  bool? _focusedSource;
  bool _sourceMayInitialize = false;
  bool _targetMayInitialize = false;
  var _sourceInput = '';
  var _targetInput = '';
  StockEntryItem? _editingItem;
  String? _originalSourceWarehouse;

  @override
  void resetSourceRackValidation() => _resetSide(true);

  @override
  void resetTargetRackValidation() => _resetSide(false);

  void _resetSide(bool source) {
    if (source) {
      _sourceRequest++;
      isSourceRackValid.value = false;
      isValidatingSourceRack.value = false;
      isCheckingSourceWarehouse.value = false;
      isLoadingRackBalance.value = false;
      sourceRackVerdict.value = null;
      rackError.value = '';
      rackBalance.value = 0;
    } else {
      _targetRequest++;
      isTargetRackValid.value = false;
      isValidatingTargetRack.value = false;
      isCheckingTargetWarehouse.value = false;
      targetRackVerdict.value = null;
      targetRackError.value = '';
    }
    validateSheet();
  }

  bool get sourceApplies => _movementSides.source;
  bool get targetApplies => _movementSides.target;

  ({bool source, bool target}) get _movementSides {
    final row = _editingItem ?? StockEntryItem(
      itemCode: itemCode.value,
      qty: 0,
      basicRate: 0,
      sWarehouse: resolvedWarehouse,
      tWarehouse: resolvedTargetWarehouse,
    );
    return row.movementSides(_parent.movementPurpose);
  }

  Future<void> chooseRowWarehouse(String warehouse, {required bool source}) async {
    if (isClosed || _submittingRow) return;
    final before = resolvedWarehouse;
    final rack = source ? sourceRackController.text : targetRackController.text;
    if (source) {
      _sourcePinned = true;
      itemSourceWarehouse.value = warehouse;
      if (before != warehouse) {
        invalidateBatchValidation();
        _batchWiseHistory.clear();
        _rackStockMap.clear();
      }
    } else {
      _targetPinned = true;
      itemTargetWarehouse.value = warehouse;
      unawaited(refreshTargetRackSuggestions());
    }
    await validateDualRack(rack, source);
    final batch = batchController.text.trim();
    if (source && !isClosed && before != warehouse &&
        resolvedWarehouse == warehouse && batch.isNotEmpty) {
      await validateBatch(batch);
    }
  }

  StockEntryItem _rowCandidate({
    required double qty,
    required String? batch,
    required String? sourceRack,
    required String? targetRack,
    required String? sourceWarehouse,
    required String? targetWarehouse,
  }) => StockEntryItem(
    name: editingItemName.value,
    itemCode: itemCode.value,
    qty: qty,
    basicRate: 0,
    batchNo: batch,
    rack: sourceRack,
    toRack: targetRack,
    sWarehouse: sourceWarehouse,
    tWarehouse: targetWarehouse,
    isFinishedItem: _editingItem?.isFinishedItem ?? 0,
    secondaryItemType: _editingItem?.secondaryItemType,
    valuationType: _editingItem?.valuationType,
  );

  bool _canRetain(bool source, RackPairVerdict? verdict) {
    if (verdict == null || verdict.isValid) return false;
    final qty = double.tryParse(qtyController.text);
    if (qty == null || qty <= 0) return false;
    final row = _rowCandidate(
      qty: qty,
      batch: warehouseValue(batchController.text),
      sourceRack: warehouseValue(sourceRackController.text),
      targetRack: warehouseValue(targetRackController.text),
      sourceWarehouse: sourceApplies ? resolvedWarehouse : _editingItem?.sWarehouse,
      targetWarehouse: targetApplies ? resolvedTargetWarehouse : _editingItem?.tWarehouse,
    );
    return _parent.canRetainSavedRack(row, source ? RackSide.source : RackSide.target);
  }

  String rackMessage(bool source) {
    final verdict = source ? sourceRackVerdict.value : targetRackVerdict.value;
    if (_canRetain(source, verdict)) return verdict!.savedMessage;
    return source ? rackError.value : targetRackError.value;
  }

  Future<void> validateDualRack(
    String input,
    bool source, {
    bool allowInitialization = false,
  }) async {
    if (isClosed || _submittingRow) return;
    final rack = input.trim();
    final text = source ? sourceRackController : targetRackController;
    if (text.text.trim() != rack) text.text = rack;
    if (source) {
      _sourceMayInitialize = allowInitialization;
    } else {
      _targetMayInitialize = allowInitialization;
    }
    _resetSide(source);
    if (rack.isEmpty) return;

    final request = source ? _sourceRequest : _targetRequest;
    final busy = source ? isValidatingSourceRack : isValidatingTargetRack;
    final checking = source ? isCheckingSourceWarehouse : isCheckingTargetWarehouse;
    final result = source ? sourceRackVerdict : targetRackVerdict;
    final error = source ? rackError : targetRackError;
    final currentWarehouse = source ? resolvedWarehouse : resolvedTargetWarehouse;
    final pinned = source ? _sourcePinned : _targetPinned;
    final applicable = source ? sourceApplies : targetApplies;
    final item = itemCode.value;
    final batch = batchController.text.trim();
    final purpose = _parent.movementPurpose;

    bool latestRequest() => !isClosed &&
        request == (source ? _sourceRequest : _targetRequest);
    bool ownsRequest() => latestRequest() &&
        item == itemCode.value &&
        purpose == _parent.movementPurpose;

    busy.value = true;
    checking.value = true;
    validateSheet();
    try {
      final verdict = await _parent.rackWarehouseResolver.check(
        rack: rack,
        rowWarehouse: currentWarehouse,
        company: _parent.company,
        side: source ? RackSide.source : RackSide.target,
        applicable: applicable,
        initializeWarehouse: !pinned &&
            (allowInitialization || warehouseValue(currentWarehouse) == null),
      );
      if (!ownsRequest() || text.text.trim() != rack ||
          currentWarehouse != (source ? resolvedWarehouse : resolvedTargetWarehouse)) {
        return;
      }
      checking.value = false;

      if (verdict.rack != rack) {
        if (source) {
          _sourceInput = verdict.rack;
        } else {
          _targetInput = verdict.rack;
        }
        text.text = verdict.rack;
      }
      result.value = verdict;
      if (!verdict.isValid) {
        error.value = verdict.message;
        return;
      }

      final warehouse = verdict.warehouse;
      if (source) {
        if (currentWarehouse != warehouse) {
          invalidateBatchValidation();
          _batchWiseHistory.clear();
          _rackStockMap.clear();
        }
        if (!pinned) itemSourceWarehouse.value = warehouse;
        if (currentWarehouse != warehouse && batch.isNotEmpty &&
            batch == batchController.text.trim()) {
          await super.validateBatch(batch);
          if (!ownsRequest()) return;
        }
        if (batch != batchController.text.trim()) return;

        isLoadingRackBalance.value = true;
        final rows = await ApiProvider().getStockBalanceWithDimension(
          itemCode: item,
          warehouse: warehouse,
          batchNo: batch.isEmpty ? null : batch,
        );
        if (!ownsRequest() || batch != batchController.text.trim()) return;
        rackBalance.value = rows.where(
          (row) => row['rack'] == verdict.rack &&
              (row['warehouse'] == null || row['warehouse'] == warehouse),
        ).fold<double>(0, (balance, row) {
          final qty = row['bal_qty'] ?? row['qty'];
          return balance + ((qty as num?)?.toDouble() ?? 0);
        });
        if (rackBalance.value <= 0) {
          error.value = 'Rack balance is ${rackBalance.value.toStringAsFixed(0)}'
              ' — cannot issue from this rack.';
        } else {
          isSourceRackValid.value = true;
        }
      } else {
        if (!pinned) itemTargetWarehouse.value = warehouse;
        isTargetRackValid.value = true;
      }
    } catch (e) {
      if (ownsRequest()) {
        error.value = 'Could not check stock for rack $rack. Retry or choose another rack.';
        log('[SE-Item] validateDualRack error: $e', name: 'SE-Item');
      }
    } finally {
      if (latestRequest()) {
        busy.value = false;
        checking.value = false;
        if (source) isLoadingRackBalance.value = false;
        validateSheet();
      }
    }
  }

  void _sourceRackChanged() {
    final text = sourceRackController.text.trim();
    if (_sourceInput == text) return;
    _sourceInput = text;
    _sourceMayInitialize = false;
    _resetSide(true);
  }

  void _targetRackChanged() {
    final text = targetRackController.text.trim();
    if (_targetInput == text) return;
    _targetInput = text;
    _targetMayInitialize = false;
    _resetSide(false);
  }

  /// Overrides [ItemSheetControllerBase.disposeControllers] to include
  /// the dual-rack TECs owned by this subclass.
  ///
  /// The base class handles the trio (batchController, rackController,
  /// qtyController) via `Future.delayed(400ms)`.  This override captures
  /// [sourceRackController] and [targetRackController] BEFORE calling
  /// `super` (which sets [_controllersDisposed] and removes listeners)
  /// and schedules their disposal with the same 400 ms delay.
  @override
  void disposeControllers() {
    final src = sourceRackController;
    final tgt = targetRackController;
    super.disposeControllers();
    Future.delayed(const Duration(milliseconds: 400), () {
      try { src.dispose(); } catch (_) {}
      try { tgt.dispose(); } catch (_) {}
    });
  }

  /// Overrides [ItemSheetControllerBase.removeSheetListeners] to also remove
  /// [validateSheet] listeners from the dual-rack TECs owned by this subclass.
  ///
  /// ## Rule 3 — tec_lifecycle_rules.dart
  ///
  /// The base implementation only knows about [batchController],
  /// [rackController], and [qtyController].  [sourceRackController] and
  /// [targetRackController] are declared here and are invisible to the base,
  /// so their listeners would otherwise survive across [prepareForItem] calls,
  /// stacking duplicate [validateSheet] invocations on every keystroke.
  ///
  /// Note: _resetSaveStateOnEdit is file-private to
  /// item_sheet_controller_base.dart and is never wired to sourceRackController
  /// or targetRackController by addSheetListeners(), so no removeListener call
  /// for it is needed or possible here.
  @override
  void removeSheetListeners() {
    try { sourceRackController.removeListener(_sourceRackChanged); } catch (_) {}
    try { targetRackController.removeListener(_targetRackChanged); } catch (_) {}
    super.removeSheetListeners();
  }

  /// Target rack gates [isSheetValid] for Material Transfer, so edits to it
  /// must re-run [validateSheet]. Removed in [removeSheetListeners].
  @override
  void addSheetListeners() {
    super.addSheetListeners();
    sourceRackController.addListener(_sourceRackChanged);
    targetRackController.addListener(_targetRackChanged);
  }

  // ── Derived / computed ────────────────────────────────────────────────────────
  double? get _posSerialCeiling {
    final serial = selectedSerial.value;
    if (serial == null || serial.isEmpty) return null;
    if (_parent.posUpload.value == null) return null;
    // Exclude the row being edited so its already-saved qty is not deducted
    // from the cap — the user is replacing that qty, not adding on top of it.
    final remaining = _parent.remainingQtyForSerial(
      serial,
      excludeItemName: editingItemName.value,
      itemGroup: itemGroup.value,
    );
    debugPrint(
      '[_posSerialCeiling] serial=$serial '
          'editingRow=${editingItemName.value} '
          'remaining=$remaining',
    );
    return remaining == double.infinity ? null : remaining;
  }

  @override
  String? get qtyInfoText {
    final eff = effectiveMaxQty;
    if (eff == double.infinity) return null;
    return 'Max: ${eff.toStringAsFixed(eff.truncateToDouble() == eff ? 0 : 2)}';
  }

  bool get _isMaterialReceiptType =>
      selectedStockEntryType.value == 'Material Receipt';

  /// Effective qty ceiling for SE: min(batchBalance, rackBalance,
  /// posSerialCeiling, mrQty) — whichever positive value is lowest.
  ///
  /// Returns [double.infinity] when no positive balance is available
  /// (open-ended entry; balances may still be loading).
  ///
  /// Overrides [ItemSheetControllerBase.effectiveMaxQty].
  @override
  double get effectiveMaxQty {
    double? ceil;

    // 1) POS serial ceiling (always honoured when present).
    //    Guard is serial != null (not serial > 0) because remaining = 0.0
    //    is a valid binding ceiling: the serial is fully consumed and the
    //    user must not be allowed to enter any qty.
    final serial = allowFullSerials.value ? null : _posSerialCeiling;
    if (serial != null) {
      debugPrint(
        '[effectiveMaxQty] POS serial ceiling=$serial '
            'batch=${batchBalance.value} rack=${rackBalance.value}',
      );
      // When serial ceiling is 0, short-circuit immediately — no other
      // balance can override a fully-consumed serial.
      if (serial == 0.0) return 0.0;
      ceil = serial;
    }

    // 2) Batch/rack balances only apply to non–Material Receipt types
    if (!_isMaterialReceiptType) {
      final batch = batchBalance.value;
      if (batch > 0) {
        ceil = (ceil == null) ? batch : (batch < ceil ? batch : ceil);
      }

      final rack = rackBalance.value;
      if (rack > 0) {
        ceil = (ceil == null) ? rack : (rack < ceil ? rack : ceil);
      }
    }

    // 3) MR-linked qty (if any) still acts as a ceiling
    final mr = _mrQty;
    if (mr != null && mr > 0) {
      ceil = (ceil == null) ? mr : (mr < ceil ? mr : ceil);
    }

    // 4) No ceiling → open-ended entry
    return ceil ?? double.infinity;
  }

  @override
  double get maxQty {
    final eff = effectiveMaxQty;
    return eff == double.infinity ? 0.0 : eff;
  }

  // ── State ──────────────────────────────────────────────────────────────────
  var uom              = ''.obs;
  var isBatchedItem    = false.obs;
  var isSerialisedItem = false.obs;
  var isEditingExisting = false.obs;

  /// Whether the item being edited/added is the finished-good row of a
  /// Manufacture Stock Entry ([StockEntryItem.isFinishedItem] == 1).
  ///
  /// When `true`, batch-balance validation is **relaxed**: a batch that
  /// exists but has a zero balance is accepted because the finished good
  /// is being *produced* (output row) — its balance starts at 0.
  ///
  /// This flag is seeded inside [_loadExistingItem] for edit mode and
  /// inside [initForNewItem] (reset to `false`) for add mode.
  var isFinishedItem = false.obs;
  final isOutputRow = false.obs;

  String? editingOriginalBatch;

  // MR-link state
  String? _mrName;
  String? _mrItemName;
  double? _mrQty;
  String? _mrUom;
  String? _mrBatch;

  @override
  bool get showSourceRack => sourceApplies || sourceRackController.text.isNotEmpty;

  @override
  bool get showTargetRack => targetApplies || targetRackController.text.isNotEmpty;

  bool get _requiresSourceRack => const {
    'Material Issue',
    'Material Transfer',
    'Material Transfer for Manufacture',
  }.contains(selectedStockEntryType.value);

  // ── Sheet-valid gate ────────────────────────────────────────────────────────
  /// Recomputes [isSheetValid] based on the current field state.
  ///
  /// ## Batch gate relaxation for Manufacture finished-good rows
  ///
  /// For [StockEntrySource.manufacture] entries, the item with
  /// [isFinishedItem] == 1 is the *output* of the production run.
  /// Its batch balance is 0 by definition (it has not yet been
  /// manufactured), so the normal [isBatchValid] gate would permanently
  /// block the save button.  When [isFinishedItem] is `true` **and**
  /// [batchController] is non-empty **and** the parent SE type is
  /// `'Manufacture'`, the batch gate is treated as satisfied regardless
  /// of the balance returned by ERP.
  ///
  /// All other validation axes (qty > 0, qty ≤ ceiling, source-rack for
  /// transfer/issue types) remain unchanged.
  @override
  void validateSheet() {
    final qty  = double.tryParse(qtyController.text);
    final ceil = effectiveMaxQty;

    final rackOk = !isValidatingSourceRack.value &&
        (_canRetain(true, sourceRackVerdict.value) ||
            (sourceRackController.text.trim().isEmpty
                ? !_requiresSourceRack
                : isSourceRackValid.value));

    final ceilOk   = ceil == double.infinity || (qty != null && qty <= ceil);
    final qtyOk    = qty != null && qty > 0;

    // ── isQtyValid / qtyError (Commit 6) ─────────────────────────────────
    if (!qtyOk) {
      isQtyValid.value = false;
      qtyError.value   = qty == null ? '' : 'Enter a quantity greater than 0';
    } else if (!ceilOk) {
      isQtyValid.value = false;
      final ceilStr = ceil.toStringAsFixed(
          ceil.truncateToDouble() == ceil ? 0 : 2);
      qtyError.value = 'Qty cannot exceed $ceilStr';
    } else {
      isQtyValid.value = true;
      qtyError.value   = '';
    }

    // Manufacture finished-good rows are outputs, not consumed stock.
    // Their batch may validly have a zero on-hand balance (it is being
    // produced right now), so we allow isBatchValid == false provided the
    // batch text is non-empty and the parent is a Manufacture SE.
    final batchOk = isBatchValid.value ||
        (isOutputRow.value && batchController.text.isNotEmpty);

    final serialOk = isInvoiceSerialSatisfied(
      source:         _parent.entrySource,
      stockEntryType: _parent.stockEntryType.value,
      serial:         selectedSerial.value,
    );

    final valid =
        !isValidatingBatch.value && batchOk && qtyOk && ceilOk &&
            rackOk && serialOk && _targetRackOk;

    isSheetValid.value = valid;

    // ── Live remaining via SerialFieldMixin ───────────────────────────────
    // computeLiveRemaining handles: no serial selected, no POS Upload loaded,
    // infinity cap (badge hidden), edit-mode double-count prevention via
    // savedQtyForRow(), and negative over-allocation values.
    computeLiveRemaining(
      currentTypedQty: qty ?? 0.0,
      editingRowId:    editingItemName.value,
    );

    final parts = <String>[];
    final serial = _posSerialCeiling;
    if (serial != null && serial > 0) parts.add('Serial: ${serial.toStringAsFixed(0)}');
    final batchBal = batchBalance.value;
    if (batchBal > 0) parts.add('Batch: ${batchBal.toStringAsFixed(0)}');
    final rackBal = rackBalance.value;
    if (rackBal > 0) parts.add('Rack: ${rackBal.toStringAsFixed(0)}');
    final mr = _mrQty;
    if (mr != null && mr > 0) parts.add('MR: ${mr.toStringAsFixed(0)}');
    qtyInfoTooltip.value = parts.isEmpty ? null : parts.join('  \u00b7  ');
  }

  /// Invoice Serial Number is mandatory only for a POS Upload-sourced
  /// Material Issue — a blank serial there reaches ERPNext as 0 and the
  /// qty is never counted against any POS line. Every other SE ignores it.
  static bool isInvoiceSerialSatisfied({
    required StockEntrySource source,
    required String? stockEntryType,
    required String? serial,
  }) {
    if (source != StockEntrySource.posUpload ||
        stockEntryType != 'Material Issue') {
      return true;
    }
    return serial != null && serial.isNotEmpty && serial != '0';
  }

  // ── adjustQty ───────────────────────────────────────────────────────────────────
  /// Increments or decrements qty by [delta], clamped to
  /// [0.0, effectiveMaxQty] (Commit 6: was clamped to double.infinity).
  @override
  void adjustQty(int delta) {
    final current = double.tryParse(qtyController.text) ?? 0.0;
    final next    = (current + delta).clamp(0.0, effectiveMaxQty);
    qtyController.text = next.toStringAsFixed(
        next.truncateToDouble() == next ? 0 : 2);
    validateSheet();
  }

  // ── deleteCurrentItem ───────────────────────────────────────────────────────────
  @override
  void deleteCurrentItem() {
    final rowId = editingItemName.value;
    if (rowId == null) return;
    final item = _parent.stockEntry.value?.items
        .firstWhereOrNull((i) => i.name == rowId);
    if (item == null) return;
    _parent.deleteItem(item);
  }

  // ── MR link ───────────────────────────────────────────────────────────────────
  void linkMrItem({
    required String mrName,
    required String itemName,
    required String uom,
    required double qty,
    String? batchNo,
  }) {
    _mrName     = mrName;
    _mrItemName = itemName;
    _mrQty      = qty;
    _mrUom      = uom;
    _mrBatch    = batchNo;
  }

  void clearMrLink() {
    _mrName = _mrItemName = _mrUom = _mrBatch = null;
    _mrQty  = null;
  }

  String? get mrName     => _mrName;
  String? get mrItemName => _mrItemName;
  double? get mrQty      => _mrQty;
  String? get mrUom      => _mrUom;
  String? get mrBatch    => _mrBatch;

  // ── Init helpers ──────────────────────────────────────────────────────────────
  void initForItem({
    required String code,
    required String name,
    required String uomValue,
    required String group,
    required bool   hasBatch,
    required bool   hasSerial,
    String variantOf       = '',
  }) {
    itemCode.value         = code;
    itemName.value         = name;
    uom.value              = uomValue;
    itemGroup.value        = group;
    this.variantOf.value   = variantOf;
    isBatchedItem.value    = hasBatch;
    isSerialisedItem.value = hasSerial;
  }

  /// Resets all sheet state for a new (add-mode) item session.
  ///
  /// ## isClosed guard
  ///
  /// Returns immediately when [isClosed] is true.  This prevents
  /// "Cannot use a disposed controller" and "Cannot write to a closed
  /// observable" exceptions on racing async paths where [prepareForItem]
  /// is still executing after the sheet has been dismissed and GetX has
  /// already called [onClose] on this controller.
  void initForNewItem() {
    if (isClosed) return;
    editingItemName.value    = null;
    isEditingExisting.value  = false;
    isFinishedItem.value = false;
    isOutputRow.value = false;
    _editingItem = null;
    _originalSourceWarehouse = null;
    _sourcePinned = false;
    _targetPinned = false;
    _sourceRequest++;
    _targetRequest++;
    _suggestionRequest++;
    targetRackSuggestions.clear();
    isLoadingTargetSuggestions.value = false;
    sourceRackVerdict.value = null;
    targetRackVerdict.value = null;
    targetRackError.value = '';
    isCheckingSourceWarehouse.value = false;
    isCheckingTargetWarehouse.value = false;
    _sourceInput = '';
    _targetInput = '';
    _sourceMayInitialize = false;
    _targetMayInitialize = false;
    editingOriginalBatch     = null;
    // Commit 6: reset docStatus → unlocks isQtyReadOnly via ever() worker.
    docStatus.value          = 0;
    clearMrLink();
    batchController.clear();
    rackController.clear();
    qtyController.clear();
    sourceRackController.clear();
    targetRackController.clear();
    isBatchValid.value    = false;
    isBatchReadOnly.value = false;
    batchError.value      = '';
    batchInfoTooltip.value = null;
    isRackValid.value     = false;
    rackError.value       = '';
    batchBalance.value    = 0.0;
    rackBalance.value     = 0.0;
    liveRemaining.value   = 0.0;
    isSheetValid.value    = false;
    isQtyValid.value      = false;
    qtyError.value        = '';
    isSourceRackValid.value      = false;
    isValidatingSourceRack.value = false;
    isTargetRackValid.value      = false;
    isValidatingTargetRack.value = false;
    isLoadingRackBalance.value   = false;
    itemSourceWarehouse.value    = null;
    itemTargetWarehouse.value    = null;
    _batchWiseHistory.clear();
    // Reset serial selection so a freshly opened sheet never inherits the
    // serial from a previous sheet session.
    selectedSerial.value = null;
    allowFullSerials.value = false;
  }

  /// Populates sheet state from an existing [StockEntryItem] (edit mode).
  ///
  /// ## isClosed guard
  ///
  /// Returns immediately when [isClosed] is true.  Without this guard,
  /// a racing dismiss between the `await ApiProvider().getDocument()`
  /// call in [initialise] and this method's synchronous TEC/Rx writes
  /// would throw "Cannot use a disposed controller".  The
  /// `addPostFrameCallback` closures below already carry `if (!isClosed)`
  /// individually; this top-level guard makes the entire method safe.
  void _loadExistingItem(
    StockEntryItem item,
    List<Map<String, dynamic>> mrReferenceItems,
  ) {
    if (isClosed) return;
    allowFullSerials.value = false;
    isEditingExisting.value = true;
    editingOriginalBatch    = item.batchNo;
    editingItemName.value   = item.name;
    _editingItem = item;
    final sides = item.movementSides(_parent.movementPurpose);
    itemSourceWarehouse.value = warehouseValue(item.sWarehouse) ??
        (sides.source ? warehouseValue(_parent.fromWarehouse.value) : null);
    itemTargetWarehouse.value = warehouseValue(item.tWarehouse) ??
        (sides.target ? warehouseValue(_parent.toWarehouse.value) : null);
    _originalSourceWarehouse = resolvedWarehouse;
    _sourcePinned = true;
    _targetPinned = true;

    // ── DEBUG: dump the full SE item row being edited ──────────────────────
    debugPrint(
      '[SE-Item][_loadExistingItem] editing row:\n'
          '  name                        : ${item.name}\n'
          '  itemCode                    : ${item.itemCode}\n'
          '  itemName                    : ${item.itemName}\n'
          '  qty                         : ${item.qty}\n'
          '  basicRate                   : ${item.basicRate}\n'
          '  batchNo                     : ${item.batchNo}\n'
          '  rack                        : ${item.rack}\n'
          '  toRack                      : ${item.toRack}\n'
          '  sWarehouse                  : ${item.sWarehouse}\n'
          '  tWarehouse                  : ${item.tWarehouse}\n'
          '  customInvoiceSerialNumber   : ${item.customInvoiceSerialNumber}\n'
          '  itemGroup                   : ${item.itemGroup}\n'
          '  customVariantOf             : ${item.customVariantOf}\n'
          '  materialRequest             : ${item.materialRequest}\n'
          '  materialRequestItem         : ${item.materialRequestItem}\n'
          '  isFinishedItem              : ${item.isFinishedItem}\n'
          '  docstatus                   : ${item.docstatus}\n'
          '  owner                       : ${item.owner}\n'
          '  creation                    : ${item.creation}\n'
          '  modified                    : ${item.modified}\n'
          '  modifiedBy                  : ${item.modifiedBy}',
    );
    // ── END DEBUG ──────────────────────────────────────────────────────────

    // fix(docstatus): docstatus belongs to the parent document, not the item
    // row. Read from parent StockEntry to drive the isQtyReadOnly lock.
    docStatus.value = _parent.stockEntry.value?.docstatus ?? 0;
    variantOf.value = item.customVariantOf ?? '';

    // Seed finished-item flag so validateSheet() can relax the
    // batch-balance gate for the Manufacture FG row.
    isFinishedItem.value = item.isFinishedItem == 1;
    isOutputRow.value = item.isOutput;

    batchController.text        = item.batchNo ?? '';
    rackController.text         = item.rack    ?? '';
    sourceRackController.text   = item.rack    ?? '';
    targetRackController.text   = item.toRack  ?? '';
    _sourceInput = sourceRackController.text.trim();
    _targetInput = targetRackController.text.trim();
    qtyController.text          = item.qty.toString();

    if (item.customInvoiceSerialNumber != null &&
        item.customInvoiceSerialNumber != '0') {
      selectedSerial.value = item.customInvoiceSerialNumber;
    }

    final mrMatch = mrReferenceItems.firstWhereOrNull(
      (r) => r['item_code'] == item.itemCode,
    );
    if (mrMatch != null) {
      linkMrItem(
        mrName:   mrMatch['parent']    as String? ?? '',
        itemName: mrMatch['item_name'] as String? ?? '',
        qty:      (mrMatch['qty'] as num?)?.toDouble() ?? 0.0,
        uom:      mrMatch['uom']       as String? ?? '',
        batchNo:  mrMatch['batch_no']  as String?,
      );
    }

    if (item.batchNo != null && item.batchNo!.isNotEmpty) {
      validateBatchOnInit(item.batchNo!);
    }
    if (item.rack != null && item.rack!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isClosed) validateDualRack(item.rack!, true);
      });
    }
    if (item.toRack != null && item.toRack!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isClosed) validateDualRack(item.toRack!, false);
      });
    }
  }

  /// Prepares this controller for a new or existing item sheet session.
  ///
  /// ## Rule 3 — tec_lifecycle_rules.dart
  ///
  /// [removeSheetListeners] is called **before** [addSheetListeners] so
  /// that any listeners wired in a previous session are removed before the
  /// new session registers its own copies.  Without this, each successive
  /// call to `prepareForItem` on a reused controller instance stacks
  /// another duplicate of every listener onto the same TECs, causing:
  ///   • Redundant `validateSheet()` calls on every keystroke.
  ///   • Stale listeners that fire after the controller is disposed,
  ///     potentially crashing in a future session.
  Future<void> prepareForItem({
    required String itemCode,
    required String itemName,
    required String uom,
    required String itemGroup,
    required bool   hasBatch,
    required bool   hasSerial,
    String variantOf              = '',
    StockEntryItem? existingItem,
    List<Map<String, dynamic>> mrReferenceItems = const [],
    String? scannedBatch,
  }) async {
    removeSheetListeners();
    initForItem(
      code:      itemCode,
      name:      itemName,
      uomValue:  uom,
      group:     itemGroup,
      variantOf: variantOf,
      hasBatch:  hasBatch,
      hasSerial: hasSerial,
    );

    initForNewItem();
    if (existingItem != null) {
      _loadExistingItem(existingItem, mrReferenceItems);
    } else {
      if (scannedBatch != null && scannedBatch.isNotEmpty) {
        batchController.text = scannedBatch;
        validateBatchOnInit(scannedBatch);
      }
    }

    // Rule 3 (tec_lifecycle_rules.dart): remove prior-session listeners
    // before registering new ones to prevent accumulation.
    addSheetListeners();
    snapshotState();
    captureSerialSnapshot();

    // Compute liveRemaining (Used / Pending) immediately so the serial
    // number field shows correct values as soon as the sheet opens —
    // without requiring the user to tap +/− first.
    // validateSheet() is normally only triggered by TEC listeners, so
    // without this call liveRemaining stays at 0.0 (its reset value)
    // until the first user interaction.
    validateSheet();
  }

  Future<void> initialise({
    required StockEntryFormController parent,
    required String code,
    required String name,
    String variantOf          = '',
    String itemName           = '',
    String itemGroup          = '',
    String? batchNo,
    StockEntryItem? editingItem,
    List<Map<String, dynamic>> mrReferenceItems = const [],
    String scannedEan8        = '',
  }) async {
    _parent = parent;

    String uomValue   = 'Nos';
    String group      = itemGroup; // Kept when the Item cannot be read.
    bool   hasBatch   = false;
    bool   hasSerial  = false;

    try {
      final meta = await ApiProvider().getDocument('Item', code);
      if (meta.statusCode == 200 && meta.data['data'] != null) {
        final d  = meta.data['data'] as Map<String, dynamic>;
        uomValue  = d['stock_uom']       as String? ?? 'Nos';
        group     = d['item_group']      as String? ?? group;
        hasBatch  = (d['has_batch_no']   as int?)    == 1;
        hasSerial = (d['has_serial_no']  as int?)    == 1;
      }
    } catch (e) {
      log('[SE-Item] initialise: failed to fetch item meta: $e', name: 'SE-Item');
    }

    if (isClosed) return;
    await prepareForItem(
      itemCode:         code,
      itemName:         itemName,
      uom:              uomValue,
      itemGroup:        group,
      variantOf:        variantOf,
      hasBatch:         hasBatch,
      hasSerial:        hasSerial,
      existingItem:     editingItem,
      mrReferenceItems: mrReferenceItems,
      scannedBatch:     batchNo,
    );

    if (scannedEan8.isNotEmpty) currentScannedEan = scannedEan8;

    unawaited(_preloadRackStockMap());
    unawaited(refreshTargetRackSuggestions());
  }

  /// Whether the sheet shows suggested target racks: the row moves stock
  /// into a rack and can still be edited.
  bool get showsTargetRackSuggestions =>
      targetApplies && docStatus.value == 0;

  /// Loads the racks that already hold this item in the target warehouse
  /// (any warehouse while none is set). Called when the item or the target
  /// warehouse changes; repeat calls are answered from cache.
  Future<void> refreshTargetRackSuggestions() async {
    if (isClosed) return;
    final item = itemCode.value;
    if (item.isEmpty || !showsTargetRackSuggestions) {
      _suggestionRequest++;
      targetRackSuggestions.clear();
      isLoadingTargetSuggestions.value = false;
      return;
    }
    final request = ++_suggestionRequest;
    final warehouse = resolvedTargetWarehouse;
    isLoadingTargetSuggestions.value = true;
    try {
      final ranked = await _suggestionLoader.load(
        itemCode: item,
        warehouse: warehouse,
      );
      if (isClosed || request != _suggestionRequest) return;
      targetRackSuggestions.assignAll(ranked);
    } finally {
      if (!isClosed && request == _suggestionRequest) {
        isLoadingTargetSuggestions.value = false;
      }
    }
  }

  /// The suggestions to show now, without the rack the stock leaves.
  List<TargetRackSuggestion> get visibleTargetSuggestions =>
      visibleTargetRackSuggestions(
        targetRackSuggestions,
        sourceRack: sourceRackController.text,
      );

  /// A suggestion chip was tapped: fill the target rack and check it like a
  /// scanned rack.
  Future<void> chooseSuggestedTargetRack(String rack) async {
    if (_submittingRow || isClosed) return;
    targetRackController.text = rack;
    await validateDualRack(rack, false, allowInitialization: true);
  }

  /// Seeds the rack → balance map that rack auto-fill and the rack picker's
  /// fallback read. Scoped to the row's batch when one is set, so a rack
  /// that holds only other batches is never offered; re-run after the batch
  /// changes ([validateBatch]).
  Future<void> _preloadRackStockMap() async {
    try {
      final warehouse = resolvedWarehouse;
      final item = itemCode.value;
      final batch = batchController.text.trim();
      final rows = await ApiProvider().getStockBalanceWithDimension(
        itemCode: item,
        warehouse: warehouse,
        batchNo: batch.isEmpty ? null : batch,
      );
      if (isClosed || item != itemCode.value || warehouse != resolvedWarehouse ||
          batch != batchController.text.trim()) {
        return;
      }
      final map = <String, double>{};
      for (final r in rows) {
        final rack = r['rack'] as String?;
        final qty = ((r['bal_qty'] ?? r['qty']) as num?)?.toDouble() ?? 0.0;
        if (rack != null && rack.isNotEmpty) map[rack] = qty;
      }
      seedRackStockMap(map);
    } catch (e) {
      log('[SE-Item] _preloadRackStockMap error: $e', name: 'SE-Item');
    }
  }

  /// Target rack is mandatory only for Material Transfer (mirrors the ERP
  /// "Stock Entry Target Rack Mandatory" Before Submit server script).
  /// [submit] only sends a validated target rack, so validity is required.
  bool get _targetRackOk => !isValidatingTargetRack.value &&
      (_canRetain(false, targetRackVerdict.value) ||
          (targetRackController.text.trim().isEmpty
              ? selectedStockEntryType.value != 'Material Transfer'
              : isTargetRackValid.value));

  var _submittingRow = false;

  @override
  Future<void> submit() async {
    if (_submittingRow || isClosed) throw const ItemSheetSubmissionCancelled();
    validateSheet();
    if (!isSheetValid.value) {
      final error = [rackMessage(true), rackMessage(false), batchError.value]
          .firstWhere((message) => message.isNotEmpty, orElse: () => 'Check the item row.');
      throw Exception(error);
    }

    final sourceWarehouse = sourceApplies ? resolvedWarehouse : _editingItem?.sWarehouse;
    final targetWarehouse = targetApplies ? resolvedTargetWarehouse : _editingItem?.tWarehouse;
    final document = _parent.stockEntry.value;
    final row = _rowCandidate(
      qty: double.parse(qtyController.text),
      batch: warehouseValue(batchController.text),
      sourceRack: warehouseValue(sourceRackController.text),
      targetRack: warehouseValue(targetRackController.text),
      sourceWarehouse: sourceWarehouse,
      targetWarehouse: targetWarehouse,
    );
    final serial = selectedSerial.value;
    final purpose = _parent.movementPurpose;
    final sourceRequest = _sourceRequest;
    final targetRequest = _targetRequest;

    bool unchanged() => !isClosed &&
        identical(_parent.stockEntry.value, document) &&
        !_parent.isStale.value &&
        _parent.movementPurpose == purpose &&
        sourceRequest == _sourceRequest &&
        targetRequest == _targetRequest &&
        warehouseValue(batchController.text) == row.batchNo &&
        warehouseValue(sourceRackController.text) == row.rack &&
        warehouseValue(targetRackController.text) == row.toRack &&
        double.tryParse(qtyController.text) == row.qty &&
        selectedSerial.value == serial &&
        (!sourceApplies || resolvedWarehouse == row.sWarehouse) &&
        (!targetApplies || resolvedTargetWarehouse == row.tWarehouse);

    _submittingRow = true;
    try {
      for (final side in [RackSide.source, RackSide.target]) {
        if (warehouseValue(_parent.rackSnapshot(row, purpose, side).rack) == null) continue;
        final verdict = await _parent.checkRowRack(row, purpose, side);
        if (!unchanged()) throw const ItemSheetSubmissionCancelled();
        if (!verdict.isValid && !_parent.canRetainSavedRack(row, side)) {
          if (side == RackSide.source) {
            sourceRackVerdict.value = verdict;
            rackError.value = verdict.message;
            isSourceRackValid.value = false;
          } else {
            targetRackVerdict.value = verdict;
            targetRackError.value = verdict.message;
            isTargetRackValid.value = false;
          }
          validateSheet();
          throw Exception(verdict.message);
        }
      }
      final rowId = row.name;
      if (rowId != null) {
        await _assertBatchOrderKept(
          rowId: rowId, qty: row.qty, batch: row.batchNo, sWh: row.sWarehouse,
        );
      }
      if (!unchanged() || !await _parent.confirmRowWarehouses(
          source: sourceApplies ? row.sWarehouse : null,
          target: targetApplies ? row.tWarehouse : null,
          rowName: rowId,
      ) || !unchanged()) {
        throw const ItemSheetSubmissionCancelled();
      }

      if (rowId != null) {
        _parent.updateItem(
          rowId, row.qty, row.batchNo, row.rack, row.toRack,
          row.sWarehouse, row.tWarehouse, serial,
          itemGroup: itemGroup.value,
          bypassPosCap: allowFullSerials.value,
        );
      } else {
        _parent.addItem(
          row.qty, row.batchNo, row.rack, row.toRack, row.sWarehouse, row.tWarehouse, serial,
          itemGroup: itemGroup.value,
          bypassPosCap: allowFullSerials.value,
        );
      }
    } finally {
      _submittingRow = false;
    }
  }

  /// Oldest stock first: an edit that reduces an older-batch row (or moves it
  /// to another batch or warehouse) frees that stock again. Refused while a
  /// newer batch of the item is on the entry. Throws the reason to show.
  Future<void> _assertBatchOrderKept({
    required String rowId,
    required double qty,
    required String? batch,
    required String? sWh,
  }) async {
    final rows  = _parent.stockEntry.value?.items ?? const <StockEntryItem>[];
    final index = rows.indexWhere((r) => r.name == rowId);
    if (index < 0) return;

    final saved = rows[index];
    final freesStock = qty < saved.qty ||
        (batch ?? '') != (saved.batchNo ?? '') ||
        (sWh ?? '') != (saved.sWarehouse ?? '');
    if (!freesStock) return;

    final edited = StockEntryItem(
      name:           saved.name,
      itemCode:       saved.itemCode,
      qty:            qty,
      basicRate:      saved.basicRate,
      batchNo:        batch,
      sWarehouse:     sWh,
      isFinishedItem: saved.isFinishedItem,
    );
    final reason = await _parent.batchOrderBreak(
      itemCode:     saved.itemCode,
      rowWarehouse: saved.sWarehouse,
      after: [
        for (var i = 0; i < rows.length; i++) i == index ? edited : rows[i],
      ],
    );
    if (reason != null) throw Exception(reason);
  }

  Worker? _serialWorker;
  Worker? _allowFullWorker;

  @override
  void onInit() {
    super.onInit();
    _serialWorker = ever<String?>(selectedSerial, (_) {
      if (!isClosed) validateSheet();
    });
    // Allow Full lifts the line's limit, so it changes the ceiling too.
    _allowFullWorker = ever<bool>(allowFullSerials, (_) {
      if (!isClosed) validateSheet();
    });
  }

  @override
  void onClose() {
    _sourceRequest++;
    _targetRequest++;
    _suggestionRequest++;
    _serialWorker?.dispose();
    _allowFullWorker?.dispose();
    disposeBarcodeListener();
    disposeAutoFillListener();
    super.onClose();
  }

  @override
  Future<void> validateBatch(String batch) async {
    if (_submittingRow) return;
    final rack = sourceRackController.text.trim();
    if (rack.isNotEmpty) _resetSide(true);
    final pending = super.validateBatch(batch);
    validateSheet();
    await pending;
    if (isClosed || batch.trim() != batchController.text.trim()) return;
    _rackStockMap.clear();
    unawaited(_preloadRackStockMap());
    if (rack.isNotEmpty && rack == sourceRackController.text.trim() &&
        !isValidatingSourceRack.value) {
      await validateDualRack(rack, true, allowInitialization: _sourceMayInitialize);
    }
    if (!isClosed) validateSheet();
  }

  Future<void> retryRack(bool source) => validateDualRack(
    source ? sourceRackController.text : targetRackController.text,
    source,
    allowInitialization: source ? _sourceMayInitialize : _targetMayInitialize,
  );

  @override
  Future<void> validateRack(String rack) => validateDualRack(rack, true);

  void seedRackStockMap(Map<String, double> map) {
    _rackStockMap
      ..clear()
      ..addAll(map);
  }

  void focusRackSide({required bool source, required bool focused}) {
    if (focused) {
      _focusedSource = source;
    } else if (_focusedSource == source) {
      _focusedSource = null;
    }
  }

  @override
  void applyRackScan(String rackId) {
    if (_submittingRow) return;
    final focused = _focusedSource;
    if (focused != null && (focused ? sourceApplies : targetApplies)) {
      unawaited(validateDualRack(rackId, focused, allowInitialization: true));
    } else if (sourceApplies && sourceRackController.text.isEmpty) {
      unawaited(validateDualRack(rackId, true, allowInitialization: true));
    } else if (targetApplies && targetRackController.text.isEmpty) {
      unawaited(validateDualRack(rackId, false, allowInitialization: true));
    } else if (sourceApplies || targetApplies) {
      unawaited(validateDualRack(
        rackId, sourceApplies, allowInitialization: true,
      ));
    }
  }

  bool get needsRackScanFallback =>
      (showSourceRack && sourceRackController.text.isEmpty) ||
          (showTargetRack && targetRackController.text.isEmpty);

  // ── Snackbar helpers ──────────────────────────────────────────────────────────
  void showError(String msg)   => GlobalSnackbar.error(message: msg);
  void showSuccess(String msg) => GlobalSnackbar.success(message: msg);
}
