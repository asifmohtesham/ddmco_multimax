import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';

/// What the fields of a row say, by field key.
typedef PackingValues = Map<String, String>;

/// The fields of the rows of Combined, under the labels the ERP has. The
/// heading, the image, the code and the quantity have places of their own;
/// what is inside them is up to the user.
final ReportFieldsDefinition packingSlipFields = const ReportFieldsDefinition(
  id: 'packing_slip_items',
  sections: [(id: 'item', title: 'Packing Slip Item')],
  fields: [
    ReportField(
      key: 'serial',
      column: (
        fieldname: 'custom_invoice_serial_number',
        label: 'Invoice Serial Number',
      ),
      section: 'item',
      defaultVisible: true,
      locked: true,
      style: NestedStyle.bold,
    ),
    ReportField(
      key: 'image',
      column: (fieldname: 'image', label: 'Item Image'),
      section: 'item',
      defaultVisible: true,
      image: true,
    ),
    ReportField(
      key: 'item_code',
      column: (fieldname: 'item_code', label: 'Item Code'),
      section: 'item',
      defaultVisible: true,
      locked: true,
      style: NestedStyle.bold,
    ),
    ReportField(
      key: 'qty',
      column: (fieldname: 'qty', label: 'Qty'),
      section: 'item',
      defaultVisible: true,
      locked: true,
      style: NestedStyle.bold,
    ),
    ReportField(
      key: 'pos_name',
      column: (fieldname: 'pos_item_name', label: 'Item Name'),
      section: 'item',
      defaultVisible: true,
      hint: 'POS Upload',
    ),
    ReportField(
      key: 'item_name',
      column: (fieldname: 'item_name', label: 'Item Name'),
      section: 'item',
      defaultVisible: true,
      hint: 'Item, when it differs',
    ),
    ReportField(
      key: 'variant_of',
      column: (fieldname: 'custom_variant_of', label: 'Variant Of'),
      section: 'item',
      defaultVisible: true,
    ),
    ReportField(
      key: 'item_group',
      column: (fieldname: 'item_group', label: 'Item Group'),
      section: 'item',
      defaultVisible: true,
    ),
    ReportField(
      key: 'batch_no',
      column: (fieldname: 'batch_no', label: 'Batch No'),
      section: 'item',
      defaultVisible: true,
    ),
    ReportField(
      key: 'uom',
      column: (fieldname: 'uom', label: 'UOM'),
      section: 'item',
      defaultVisible: true,
    ),
  ],
  alwaysShown: '',
).immutable();

/// '1. Card Holder 6 Slot' over the row; what tells items apart inside the
/// Item Code; the UOM beside the quantity.
const FieldsLayout packingSlipFieldsLayout = (
  order: <String>[],
  columns: 0,
  cells: {
    'serial': FieldCell(
      nested: [
        NestedField(key: 'pos_name', style: NestedStyle.bold, label: true),
      ],
      horizontal: true,
    ),
    'item_code': FieldCell(
      nested: [
        NestedField(key: 'item_name', style: NestedStyle.normal, label: true),
        NestedField(key: 'variant_of', style: NestedStyle.normal, label: true),
        NestedField(key: 'item_group', style: NestedStyle.normal, label: true),
        NestedField(key: 'batch_no', style: NestedStyle.normal, label: true),
      ],
    ),
    'qty': FieldCell(
      nested: [
        NestedField(key: 'uom', style: NestedStyle.secondary, label: false),
      ],
      horizontal: true,
    ),
  },
);

/// A made-up row for the Fields sheet, with every field filled in.
const PackingValues packingSlipExample = {
  'serial': '3',
  'pos_name': 'Belt Reversible 35 mm',
  'item_code': '8300118',
  'item_name': 'Belt Strap Reversible Black',
  'variant_of': 'BRV',
  'item_group': 'Belt Straps',
  'batch_no': 'BR-2609-11',
  'qty': '120',
  'uom': 'Nos',
};

/// The fields inside [field] that have something to say in [values].
List<PlacedField> packingKids(PlacedField field, PackingValues values) => [
  for (final kid in field.shownKids)
    if ((values[kid.key] ?? '').isNotEmpty) kid,
];

/// What a heading over [rows] says: each value once.
PackingValues joinPackingValues(Iterable<PackingValues> rows) {
  final all = <String, Set<String>>{};
  for (final row in rows) {
    for (final MapEntry(:key, :value) in row.entries) {
      if (value.isNotEmpty) (all[key] ??= {}).add(value);
    }
  }
  return {
    for (final MapEntry(:key, :value) in all.entries) key: value.join(', '),
  };
}
