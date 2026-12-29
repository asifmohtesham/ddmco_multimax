import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';

PackingSlip _slip(List<num?> quantities, {int docstatus = 0}) =>
    PackingSlip.fromJson({
      'name': 'MAT-PAC-0001',
      'delivery_note': 'MAT-DN-0001',
      'docstatus': docstatus,
      'items': [
        for (final (i, qty) in quantities.indexed)
          {'name': 'row-$i', 'item_code': 'ITEM-$i', 'qty': qty},
      ],
    });

void main() {
  group('PackingSlip.totalQty', () {
    test('sums the rows, whole or fractional', () {
      expect(_slip([48, 48, 48]).totalQty, 144);
      expect(_slip([48, 1.5, null]).totalQty, 49.5);
    });

    test('is zero without rows', () {
      expect(_slip([]).totalQty, 0);
      expect(PackingSlip.fromJson({'name': 'LIST-ROW'}).totalQty, 0);
    });

    test('follows an unsaved row change', () {
      final slip = _slip([48, 48]);
      expect(slip.copyWith(items: [slip.items.first]).totalQty, 48);
    });
  });
}
