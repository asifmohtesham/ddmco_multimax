import 'package:get/get.dart';
import 'package:multimax/app/data/models/workflow_action.dart';

class PosUpload {
  /// POS Upload statuses in list filter order, including the delivery workflow
  /// states on sites where it is installed.
  ///
  /// POS Upload is a custom, non-submittable site DocType. Without the workflow,
  /// its permlevel 1 Status select accepts blank, Pending, In Progress,
  /// Completed and Cancelled. The form offers the four non-blank manual
  /// statuses, and [PosUpload.fromJson] displays blank as Pending.
  static const List<String> statusOptions = [
    'Pending',
    'In Progress',
    'To Deliver',
    'Out for Delivery',
    'Delivered',
    'Completed',
    'Cancelled',
  ];

  static final _workflowStates = <WorkflowStateInfo>[].obs;

  /// Records the server workflow's states (see
  /// `PosUploadProvider.loadWorkflowStates`).
  static void setWorkflowStates(List<WorkflowStateInfo> states) =>
      _workflowStates.assignAll(states);

  /// [statusOptions] plus any state the server workflow adds, in workflow
  /// order before Cancelled. Reactive: read it inside `Obx` and a state
  /// added on the server appears once the workflow is loaded.
  static List<String> get statuses {
    final extra = [
      for (final state in _workflowStates)
        if (!statusOptions.contains(state.name)) state.name,
    ];
    if (extra.isEmpty) return statusOptions;
    final cancelled = statusOptions.indexOf('Cancelled');
    return [
      ...statusOptions.take(cancelled),
      ...extra,
      ...statusOptions.skip(cancelled),
    ];
  }

  /// The Desk style of a workflow state (`Primary`, `Success`, …), or null.
  static String? workflowStyle(String status) {
    for (final state in _workflowStates) {
      if (state.name == status) return state.style;
    }
    return null;
  }

  final String name;

  /// The customer's name as imported (Tally's party ledger name): free text,
  /// kept as the evidence. See [customerLink] for the Customer record.
  final String customer;

  /// The Customer record (`customer_link`), filled by the server from the
  /// imported name or the Delivery Note, or set by hand. Null when no
  /// Customer matched, or on sites without the field.
  final String? customerLink;

  /// Whether the site has `customer_link` and it is empty: no Customer record
  /// matches the imported name yet. False on sites without the field.
  final bool customerUnmatched;

  /// The Customer a new Delivery Note for this upload is for: the linked
  /// record, else the imported name (sites without the field, where the name
  /// often is the Customer's ID).
  String get deliveryCustomer => customerLink ?? customer;

  final String date;
  final String modified;
  final String creation;
  final String status;
  final String? returnReason;
  final double? totalAmount;
  final double? totalQty;
  final List<PosUploadItem> items;

  bool get isInPreparation => status == 'Pending' || status == 'In Progress';

  PosUpload({
    required this.name,
    required this.customer,
    this.customerLink,
    this.customerUnmatched = false,
    required this.date,
    required this.modified,
    required this.creation,
    required this.status,
    this.returnReason,
    this.totalAmount,
    this.totalQty,
    required this.items,
  });

  factory PosUpload.fromJson(Map<String, dynamic> json) {
    var itemsList = json['items'] as List? ?? [];
    List<PosUploadItem> items = itemsList
        .map((i) => PosUploadItem.fromJson(i))
        .toList();

    final status = json['status']?.toString() ?? '';
    final returnReason = json['custom_return_reason']?.toString() ?? '';

    return PosUpload(
      name: json['name'] ?? '',
      customer: json['customer'] ?? '',
      customerLink: _text(json['customer_link']).isEmpty
          ? null
          : _text(json['customer_link']),
      customerUnmatched:
          json.containsKey('customer_link') &&
          _text(json['customer_link']).isEmpty,
      date: json['date'] ?? '',
      modified: json['modified'] ?? '',
      creation: json['creation'] ?? '',
      status: status.trim().isEmpty ? 'Pending' : status,
      returnReason: returnReason.trim().isEmpty ? null : returnReason,
      totalAmount: (json['total_amount'] as num?)?.toDouble(),
      // Pieces. Sites with the ERPNext-style field names keep it in
      // `total_stock_qty` (their `total_qty` may become the sum of `qty`, in
      // the rate's unit); older sites in `total_qty`.
      totalQty: preferNew(
        _toDouble(json['total_stock_qty']),
        _toDouble(json['total_qty']),
      ),
      items: items,
    );
  }

  /// The [newer] field's value, else the [older] one's. A zero [newer] value
  /// gives way to a non-zero [older] one: during the schema transition a row
  /// saved before the migration may carry the new field at its default 0.
  static double? preferNew(double? newer, double? older) {
    if (newer != null && (newer != 0 || older == null)) return newer;
    return older ?? newer;
  }
}

double? _toDouble(Object? value) => switch (value) {
  num v => v.toDouble(),
  String v => double.tryParse(v.trim()),
  _ => null,
};

String _text(Object? value) => value is String ? value.trim() : '';

class PosUploadItem {
  final int idx;
  final String refCode;

  /// The item as imported (Tally's stock item name): free text. Often a
  /// product line that several Items share, so [itemCode] may stay empty.
  final String itemName;

  /// The Item record (`item_code`), when the Delivery Note line or the
  /// customer code names exactly one. Null otherwise and on older sites.
  final String? itemCode;

  /// Always in single pieces: `stock_qty` on sites with the ERPNext-style
  /// field names, `quantity` on older ones. Never `qty`, which is in the
  /// rate's unit (e.g. 50 Doz).
  final double quantity;
  final double rate;

  /// Unit the [rate] is quoted in (e.g. `Doz`, `Nos`): `rate_uom`, or `uom`
  /// on older sites. Empty on rows uploaded before the field existed.
  final String uom;
  final double amount;

  /// Quantity in the rate's unit ([uom]); null on older sites.
  final double? qty;

  /// The row's own `uom` field: the unit [qty] is in. Null when empty.
  final String? qtyUom;

  /// Pieces per [uom] (e.g. 12 for Doz); null on older sites.
  final double? conversionFactor;

  /// The unit [quantity] is counted in (e.g. `Nos`); null on older sites.
  final String? stockUom;

  /// Rate per [stockUom]; null on older sites.
  final double? stockUomRate;

  /// Unit to show beside [quantity]: [stockUom], or `pcs` on older sites.
  String get quantityUnit => stockUom ?? 'pcs';

  /// Whether a Delivery Note row in [rowUom] may sit on this line: its unit
  /// must be [stockUom], since the line's [quantity] caps the row's qty as
  /// is. True when either unit is unknown (older sites, unsaved rows).
  bool acceptsRowUom(String? rowUom) {
    final row = (rowUom ?? '').trim().toLowerCase();
    return stockUom == null || row.isEmpty || row == stockUom!.toLowerCase();
  }

  /// Unit to show beside [rate] when it is not the one [quantity] is counted
  /// in (e.g. `Doz` against `Nos`); null when they match or it is unknown.
  String? get rateUnit =>
      uom.isEmpty || uom.toLowerCase() == stockUom?.toLowerCase() ? null : uom;

  PosUploadItem({
    required this.idx,
    this.refCode = '',
    required this.itemName,
    this.itemCode,
    required this.quantity,
    required this.rate,
    this.uom = '',
    required this.amount,
    this.qty,
    this.qtyUom,
    this.conversionFactor,
    this.stockUom,
    this.stockUomRate,
  });

  factory PosUploadItem.fromJson(Map<String, dynamic> json) {
    final rateUom = _text(json['rate_uom']);
    final stockUom = _text(json['stock_uom']);
    final qtyUom = _text(json['uom']);
    return PosUploadItem(
      idx: json['idx'] ?? 0,
      refCode: json['ref_code'] ?? '',
      itemName: json['item_name'] ?? '',
      itemCode: _text(json['item_code']).isEmpty
          ? null
          : _text(json['item_code']),
      quantity:
          PosUpload.preferNew(
            _toDouble(json['stock_qty']),
            _toDouble(json['quantity']),
          ) ??
          0.0,
      rate: (json['rate'] as num?)?.toDouble() ?? 0.0,
      uom: rateUom.isNotEmpty ? rateUom : qtyUom,
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      qty: _toDouble(json['qty']),
      qtyUom: qtyUom.isEmpty ? null : qtyUom,
      conversionFactor: _toDouble(json['conversion_factor']),
      stockUom: stockUom.isEmpty ? null : stockUom,
      stockUomRate: _toDouble(json['stock_uom_rate']),
    );
  }
}
