class DeliveryNote {
  final String name;
  final String customer;
  final double grandTotal;
  final String postingDate;
  final String modified;
  final String creation;
  final String status;
  final String currency;
  final String? poNo;
  final double totalQty;
  final int docstatus;

  /// Goods coming back (`is_return`); such a note is never packed.
  final bool isReturn;
  final String? setWarehouse;
  final String? setTargetWarehouse;
  final String? company;
  final String? owner;
  final String? modifiedBy;
  final List<DeliveryNoteItem> items;

  DeliveryNote({
    required this.name,
    required this.customer,
    required this.grandTotal,
    required this.postingDate,
    required this.modified,
    required this.creation,
    required this.status,
    required this.currency,
    this.poNo,
    required this.totalQty,
    required this.docstatus,
    this.isReturn = false,
    this.setWarehouse,
    this.setTargetWarehouse,
    this.company,
    this.owner,
    this.modifiedBy,
    required this.items,
  });

  factory DeliveryNote.fromJson(Map<String, dynamic> json) {
    var itemsList = json['items'] as List? ?? [];
    List<DeliveryNoteItem> items =
        itemsList.map((i) => DeliveryNoteItem.fromJson(i)).toList();

    return DeliveryNote(
      name: json['name'] ?? '',
      customer: json['customer'] ?? '',
      grandTotal: _parseDouble(json['grand_total']),
      postingDate: json['posting_date'] ?? '',
      modified: json['modified'] ?? '',
      creation: json['creation'] ?? DateTime.now().toString(),
      status: json['status'] ?? 'Draft',
      currency: json['currency'] ?? 'AED',
      poNo: json['po_no'],
      totalQty: _parseDouble(json['total_qty']),
      docstatus: _parseInt(json['docstatus']),
      isReturn: _parseInt(json['is_return']) != 0,
      setWarehouse: json['set_warehouse'],
      setTargetWarehouse: json['set_target_warehouse'],
      company: json['company'],
      owner: json['owner'],
      modifiedBy: json['modified_by'],
      items: items,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'modified': modified,
      'customer': customer,
      'posting_date': postingDate,
      'currency': currency,
      'po_no': poNo,
      'docstatus': docstatus,
      'set_warehouse': setWarehouse,
      if (setTargetWarehouse != null)
        'set_target_warehouse': setTargetWarehouse,
      if (company != null) 'company': company,
      'grand_total': grandTotal,
      'total_qty': totalQty,
      'items': items.map((e) => e.toJson()).toList(),
    };
  }

  DeliveryNote copyWith({
    String? name,
    String? customer,
    double? grandTotal,
    String? postingDate,
    String? modified,
    String? creation,
    String? status,
    String? currency,
    String? poNo,
    double? totalQty,
    int? docstatus,
    String? setWarehouse,
    String? setTargetWarehouse,
    String? company,
    String? owner,
    String? modifiedBy,
    List<DeliveryNoteItem>? items,
  }) {
    return DeliveryNote(
      name: name ?? this.name,
      customer: customer ?? this.customer,
      grandTotal: grandTotal ?? this.grandTotal,
      postingDate: postingDate ?? this.postingDate,
      modified: modified ?? this.modified,
      creation: creation ?? this.creation,
      status: status ?? this.status,
      currency: currency ?? this.currency,
      poNo: poNo ?? this.poNo,
      totalQty: totalQty ?? this.totalQty,
      docstatus: docstatus ?? this.docstatus,
      isReturn: isReturn,
      setWarehouse: setWarehouse ?? this.setWarehouse,
      setTargetWarehouse: setTargetWarehouse ?? this.setTargetWarehouse,
      company: company ?? this.company,
      owner: owner ?? this.owner,
      modifiedBy: modifiedBy ?? this.modifiedBy,
      items: items ?? this.items,
    );
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}

class DeliveryNoteItem {
  final String? name;
  final String itemCode;
  final double qty;
  final double rate;
  final String? itemName;
  final String? countryOfOrigin;
  final String? uom;
  final String? customInvoiceSerialNumber;
  final String? rack;
  final String? batchNo;
  final String? owner;
  final String? creation;
  final String? modifiedBy;
  final String? modified;
  final int? idx;
  final String? customVariantOf;
  final String? itemGroup;
  final String? image;
  final double? packedQty;
  final double? companyTotalStock;
  final int docstatus;
  final String? warehouse;
  final String? targetWarehouse;
  final String? toRack;

  /// Sales Order link — ERPNext advances the SO's per_delivered only through
  /// these, so they must survive every save.
  final String? againstSalesOrder;
  final String? soDetail;
  final double? conversionFactor;

  /// Read only: the server derives both from [qty] and [conversionFactor].
  final String? stockUom;
  final double? stockQty;

  DeliveryNoteItem({
    this.name,
    required this.itemCode,
    required this.qty,
    required this.rate,
    this.itemName,
    this.countryOfOrigin,
    this.uom,
    this.customInvoiceSerialNumber,
    this.rack,
    this.batchNo,
    this.owner,
    this.creation,
    this.modifiedBy,
    this.modified,
    this.idx,
    this.customVariantOf,
    this.itemGroup,
    this.image,
    this.packedQty,
    this.companyTotalStock,
    this.docstatus = 0,
    this.warehouse,
    this.targetWarehouse,
    this.toRack,
    this.againstSalesOrder,
    this.soDetail,
    this.conversionFactor,
    this.stockUom,
    this.stockQty,
  });

  factory DeliveryNoteItem.fromJson(Map<String, dynamic> json) {
    return DeliveryNoteItem(
      name: json['name'],
      itemCode: json['item_code'] ?? '',
      qty: DeliveryNote._parseDouble(json['qty']),
      rate: DeliveryNote._parseDouble(json['rate']),
      itemName: json['item_name'],
      countryOfOrigin: json['country_of_origin'],
      uom: json['uom'],
      customInvoiceSerialNumber:
          json['custom_invoice_serial_number']?.toString(),
      rack: json['rack'],
      batchNo: json['batch_no'],
      owner: json['owner'],
      creation: json['creation'],
      modifiedBy: json['modified_by'],
      modified: json['modified'],
      idx: DeliveryNote._parseInt(json['idx']),
      customVariantOf: json['custom_variant_of'],
      itemGroup: json['item_group'],
      image: json['image'],
      packedQty: DeliveryNote._parseDouble(json['packed_qty']),
      companyTotalStock:
          DeliveryNote._parseDouble(json['company_total_stock']),
      docstatus: DeliveryNote._parseInt(json['docstatus']),
      warehouse: json['warehouse'] as String?,
      targetWarehouse: json['target_warehouse'] as String?,
      toRack: json['to_rack'] as String?,
      againstSalesOrder: json['against_sales_order'] as String?,
      soDetail: json['so_detail'] as String?,
      conversionFactor: json['conversion_factor'] == null
          ? null
          : DeliveryNote._parseDouble(json['conversion_factor']),
      stockUom: json['stock_uom']?.toString(),
      stockQty: json['stock_qty'] == null
          ? null
          : DeliveryNote._parseDouble(json['stock_qty']),
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = {
      'item_code': itemCode,
      'qty': qty,
      'rate': rate,
      'uom': uom,
      'custom_invoice_serial_number': customInvoiceSerialNumber,
      'rack': rack,
      'batch_no': batchNo,
    };
    if (name != null && !name!.startsWith('local_')) {
      data['name'] = name;
    }
    if (warehouse != null) {
      data['warehouse'] = warehouse;
    }
    if (targetWarehouse != null) data['target_warehouse'] = targetWarehouse;
    if (toRack != null) data['to_rack'] = toRack;
    if (againstSalesOrder != null && againstSalesOrder!.isNotEmpty) {
      data['against_sales_order'] = againstSalesOrder;
      data['so_detail'] = soDetail;
    }
    if (conversionFactor != null) {
      data['conversion_factor'] = conversionFactor;
    }
    return data;
  }

  DeliveryNoteItem copyWith({
    String? name,
    String? itemCode,
    double? qty,
    double? rate,
    String? itemName,
    String? countryOfOrigin,
    String? uom,
    String? customInvoiceSerialNumber,
    String? rack,
    String? batchNo,
    String? owner,
    String? creation,
    String? modifiedBy,
    String? modified,
    int? idx,
    String? customVariantOf,
    String? itemGroup,
    String? image,
    double? packedQty,
    double? companyTotalStock,
    int? docstatus,
    String? warehouse,
    String? targetWarehouse,
    String? toRack,
    String? againstSalesOrder,
    String? soDetail,
    double? conversionFactor,
  }) {
    return DeliveryNoteItem(
      name: name ?? this.name,
      itemCode: itemCode ?? this.itemCode,
      qty: qty ?? this.qty,
      rate: rate ?? this.rate,
      itemName: itemName ?? this.itemName,
      countryOfOrigin: countryOfOrigin ?? this.countryOfOrigin,
      uom: uom ?? this.uom,
      customInvoiceSerialNumber:
          customInvoiceSerialNumber ?? this.customInvoiceSerialNumber,
      rack: rack ?? this.rack,
      batchNo: batchNo ?? this.batchNo,
      owner: owner ?? this.owner,
      creation: creation ?? this.creation,
      modifiedBy: modifiedBy ?? this.modifiedBy,
      modified: modified ?? this.modified,
      idx: idx ?? this.idx,
      customVariantOf: customVariantOf ?? this.customVariantOf,
      itemGroup: itemGroup ?? this.itemGroup,
      image: image ?? this.image,
      packedQty: packedQty ?? this.packedQty,
      companyTotalStock: companyTotalStock ?? this.companyTotalStock,
      docstatus: docstatus ?? this.docstatus,
      warehouse: warehouse ?? this.warehouse,
      targetWarehouse: targetWarehouse ?? this.targetWarehouse,
      toRack: toRack ?? this.toRack,
      againstSalesOrder: againstSalesOrder ?? this.againstSalesOrder,
      soDetail: soDetail ?? this.soDetail,
      conversionFactor: conversionFactor ?? this.conversionFactor,
      stockUom: stockUom,
      // The saved figure does not follow an unsaved quantity or unit.
      stockQty: qty == null && uom == null && conversionFactor == null
          ? stockQty
          : null,
    );
  }
}
