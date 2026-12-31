import 'package:intl/intl.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';

/// The POS Upload Item child table's fields, in the DocType's own order and
/// under its own labels. `item_name` is the card's title and cannot be hidden.
const posUploadItemLabels = <String, String>{
  'item_name': 'Item Name',
  'ref_code': 'Ref Code',
  'qty': 'Quantity',
  'uom': 'UOM',
  'rate_uom': 'Rate UOM',
  'rate': 'Rate',
  'conversion_factor': 'UOM Conversion Factor',
  'stock_uom': 'Stock UOM',
  'stock_qty': 'Qty in Stock UOM',
  'stock_uom_rate': 'Rate of Stock UOM',
  'amount': 'Amount',
};

/// The cells the item card starts with. Each quantity and the rate carry
/// their unit beside them (see [posUploadItemLayout]), so the units have no
/// cell of their own.
const _defaultVisible = {'qty', 'stock_qty', 'rate', 'amount'};

final ReportFieldsDefinition posUploadItemFields = ReportFieldsDefinition(
  id: 'pos_upload_items',
  sections: const [(id: 'item', title: 'POS Upload Item')],
  fields: [
    for (final MapEntry(:key, :value) in posUploadItemLabels.entries)
      ReportField(
        key: key,
        column: (fieldname: key, label: value),
        section: 'item',
        defaultVisible: _defaultVisible.contains(key),
        locked: key == 'item_name',
        labelled: key != 'item_name',
        style: NestedStyle.bold,
      ),
  ],
  alwaysShown:
      'Row number, match status, packing progress and case chips stay visible.',
).immutable();

/// The card as it starts: as many cells to a line as fit, Ref Code as a
/// subtitle under the item name (left out on rows without one), and the unit
/// of each quantity and of the rate beside its value.
const FieldsLayout posUploadItemLayout = (
  order: [
    'ref_code',
    'qty',
    'uom',
    'stock_qty',
    'stock_uom',
    'rate',
    'rate_uom',
    'conversion_factor',
    'stock_uom_rate',
    'amount',
  ],
  columns: 0,
  cells: {
    'item_name': FieldCell(
      nested: [
        NestedField(
          key: 'ref_code',
          style: NestedStyle.secondary,
          label: false,
        ),
      ],
    ),
    'qty': FieldCell(
      nested: [
        NestedField(key: 'uom', style: NestedStyle.secondary, label: false),
      ],
      horizontal: true,
    ),
    'stock_qty': FieldCell(
      nested: [
        NestedField(
          key: 'stock_uom',
          style: NestedStyle.secondary,
          label: false,
        ),
      ],
      horizontal: true,
    ),
    'rate': FieldCell(
      nested: [
        NestedField(
          key: 'rate_uom',
          style: NestedStyle.secondary,
          label: false,
        ),
      ],
      horizontal: true,
    ),
  },
);

/// The item card's stat keys, in child-table order (`item_name` is the title).
final List<String> posUploadItemStatKeys = List.unmodifiable(
  posUploadItemLabels.keys.where((key) => key != 'item_name'),
);

final _money = NumberFormat('#,##0.00');
final _preciseMoney = NumberFormat('#,##0.00####');
final _number = NumberFormat('#,##0.######');

String _qty(double value) =>
    value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 2);

String _text(String? value) =>
    value == null || value.trim().isEmpty ? '—' : value.trim();

/// The text shown for [key] on an item card; a dash when the row or the site
/// has no value for it.
String posUploadItemFieldValue(String key, PosUploadItem item) => switch (key) {
  'item_name' => _text(item.itemName),
  'ref_code' => _text(item.refCode),
  'qty' => item.qty == null ? '—' : _qty(item.qty!),
  'uom' => _text(item.qtyUom),
  'rate_uom' => _text(item.uom),
  'rate' => _money.format(item.rate),
  'conversion_factor' =>
    item.conversionFactor == null ? '—' : _number.format(item.conversionFactor),
  'stock_uom' => _text(item.stockUom),
  'stock_qty' => _qty(item.quantity),
  'stock_uom_rate' =>
    item.stockUomRate == null ? '—' : _preciseMoney.format(item.stockUomRate),
  'amount' => _money.format(item.amount),
  _ => '—',
};

/// A made-up line for the Fields sheet, with every field filled in.
final posUploadItemExample = PosUploadItem(
  idx: 1,
  itemName: 'Belt Reversible 35 mm',
  refCode: 'RC-1042',
  qty: 10,
  qtyUom: 'Doz',
  rate: 180,
  uom: 'Doz',
  conversionFactor: 12,
  stockUom: 'Nos',
  quantity: 120,
  stockUomRate: 15,
  amount: 1800,
);
