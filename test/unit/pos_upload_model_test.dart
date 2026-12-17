import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';

void main() {
  group('PosUpload.fromJson', () {
    test('reads all seven canonical statuses', () {
      const statuses = [
        'Pending',
        'In Progress',
        'To Deliver',
        'Out for Delivery',
        'Delivered',
        'Completed',
        'Cancelled',
      ];
      expect(PosUpload.statusOptions, statuses);
      for (final status in statuses) {
        expect(PosUpload.fromJson({'status': status}).status, status);
      }
    });

    test('defaults missing, null and blank status to Pending', () {
      expect(PosUpload.fromJson({}).status, 'Pending');
      for (final status in [null, '', ' \t']) {
        expect(PosUpload.fromJson({'status': status}).status, 'Pending');
      }
    });

    test('preserves legacy and unknown status labels verbatim', () {
      for (final status in ['Draft', 'Submitted', '  Awaiting review ']) {
        expect(PosUpload.fromJson({'status': status}).status, status);
      }
    });

    test('reads optional return reasons and preserves unrecognized labels', () {
      expect(PosUpload.fromJson({}).returnReason, isNull);
      for (final reason in [null, '', '  ']) {
        expect(
          PosUpload.fromJson({'custom_return_reason': reason}).returnReason,
          isNull,
        );
      }
      for (final reason in ['Late', 'Rejected', 'Other', ' New reason ']) {
        expect(
          PosUpload.fromJson({'custom_return_reason': reason}).returnReason,
          reason,
        );
      }
    });
  });

  group('PosUploadItem.fromJson', () {
    test('parses ref_code alongside the existing fields', () {
      final item = PosUploadItem.fromJson({
        'idx': 3,
        'ref_code': 'CUST-REF-9',
        'item_name': 'Strap 20mm',
        'quantity': 4,
        'rate': 1.5,
        'amount': 6.0,
      });
      expect(item.idx, 3);
      expect(item.refCode, 'CUST-REF-9');
      expect(item.itemName, 'Strap 20mm');
      expect(item.quantity, 4);
    });

    test('parses uom, the unit the rate is quoted in', () {
      final item = PosUploadItem.fromJson({
        'idx': 1,
        'item_name': 'WALLETS GOAT HQ',
        'rate': 220,
        'uom': 'Doz',
        'quantity': 120,
        'amount': 2200,
      });
      expect(item.uom, 'Doz');
    });

    test('missing or null uom defaults to empty string', () {
      expect(PosUploadItem.fromJson({'idx': 1, 'item_name': 'X'}).uom, '');
      expect(
        PosUploadItem.fromJson({'idx': 1, 'item_name': 'X', 'uom': null}).uom,
        '',
      );
    });

    test('missing ref_code defaults to empty string', () {
      final item = PosUploadItem.fromJson({'idx': 1, 'item_name': 'X'});
      expect(item.refCode, '');
    });
  });

  group('POS Upload schema migration', () {
    // Old schema (live today): quantity in pieces, uom = rate unit.
    const oldItem = {
      'idx': 1,
      'item_name': 'WALLETS GOAT HQ',
      'ref_code': '5067101',
      'rate': 220,
      'uom': 'Doz',
      'quantity': 600,
      'amount': 11000,
    };

    // New schema: qty in the rate's unit, stock_qty in pieces.
    const newItem = {
      'idx': 1,
      'item_name': 'WALLETS GOAT HQ',
      'ref_code': '5067101',
      'qty': 50,
      'rate_uom': 'Doz',
      'rate': 220,
      'conversion_factor': 12,
      'stock_uom': 'Nos',
      'stock_qty': 600,
      'stock_uom_rate': 18.3333,
      'amount': 11000,
    };

    test('old-only item: pieces from quantity, unit from uom', () {
      final item = PosUploadItem.fromJson(oldItem);
      expect(item.quantity, 600);
      expect(item.uom, 'Doz');
      expect(item.rate, 220);
      expect(item.amount, 11000);
      expect(item.qty, isNull);
      expect(item.conversionFactor, isNull);
      expect(item.stockUom, isNull);
      expect(item.stockUomRate, isNull);
    });

    test('new-only item: pieces from stock_qty, never qty', () {
      final item = PosUploadItem.fromJson(newItem);
      expect(item.quantity, 600);
      expect(item.uom, 'Doz');
      expect(item.qty, 50);
      expect(item.conversionFactor, 12);
      expect(item.stockUom, 'Nos');
      expect(item.stockUomRate, 18.3333);
    });

    test('transition item: new fields win over old ones', () {
      final item = PosUploadItem.fromJson({
        ...newItem,
        'quantity': 999, // stale old value
        'uom': 'Nos',
      });
      expect(item.quantity, 600);
      expect(item.uom, 'Doz');
      expect(item.qty, 50);
    });

    test('qty alone is not read as pieces', () {
      final item = PosUploadItem.fromJson({'idx': 1, 'item_name': 'X', 'qty': 4});
      expect(item.quantity, 0);
      expect(item.qty, 4);
    });

    test('blank rate_uom falls back to uom', () {
      for (final blank in [null, '', '  ']) {
        final item = PosUploadItem.fromJson({
          ...oldItem,
          'rate_uom': blank,
        });
        expect(item.uom, 'Doz');
      }
    });

    test('display units: quantity in stock_uom, rate unit only when it differs',
        () {
      final dozen = PosUploadItem.fromJson(newItem);
      expect(dozen.quantityUnit, 'Nos');
      expect(dozen.rateUnit, 'Doz');

      final pieces = PosUploadItem.fromJson({...newItem, 'rate_uom': 'nos'});
      expect(pieces.rateUnit, isNull);

      final old = PosUploadItem.fromJson(oldItem);
      expect(old.quantityUnit, 'pcs');
      expect(old.rateUnit, 'Doz');
      expect(PosUploadItem.fromJson({'idx': 1, 'item_name': 'X'}).rateUnit,
          isNull);
    });

    test('a Delivery Note row must be in the line stock_uom', () {
      final line = PosUploadItem.fromJson(newItem);
      expect(line.acceptsRowUom('Nos'), isTrue);
      expect(line.acceptsRowUom(' nos '), isTrue);
      expect(line.acceptsRowUom('Doz'), isFalse);
      // Unknown on either side is not a mismatch.
      expect(line.acceptsRowUom(null), isTrue);
      expect(PosUploadItem.fromJson(oldItem).acceptsRowUom('Doz'), isTrue);
    });

    test('unbackfilled stock_qty of 0 gives way to quantity', () {
      final item = PosUploadItem.fromJson({
        ...oldItem,
        'stock_qty': 0,
      });
      expect(item.quantity, 600);
      expect(
        PosUploadItem.fromJson({'idx': 1, 'item_name': 'X', 'stock_qty': 0})
            .quantity,
        0,
      );
    });

    test('new numbers sent as strings or nulls parse safely', () {
      final item = PosUploadItem.fromJson({
        'idx': 1,
        'item_name': 'X',
        'stock_qty': '24',
        'qty': '2',
        'conversion_factor': null,
        'stock_uom': null,
        'stock_uom_rate': 'n/a',
      });
      expect(item.quantity, 24);
      expect(item.qty, 2);
      expect(item.conversionFactor, isNull);
      expect(item.stockUom, isNull);
      expect(item.stockUomRate, isNull);
    });

    test('parent total in pieces: total_stock_qty, else total_qty', () {
      expect(PosUpload.fromJson({'total_qty': 600}).totalQty, 600);
      expect(PosUpload.fromJson({'total_stock_qty': 600}).totalQty, 600);
      // Transition: total_qty may already be the sum of qty (dozens).
      expect(
        PosUpload.fromJson({'total_stock_qty': 600, 'total_qty': 50}).totalQty,
        600,
      );
      expect(PosUpload.fromJson({}).totalQty, isNull);
    });

    test('whole document: items keep pieces on every schema', () {
      for (final row in [
        oldItem,
        newItem,
        {...newItem, 'quantity': 600, 'uom': 'Doz'},
      ]) {
        final upload = PosUpload.fromJson({
          'name': 'KA-0001',
          'items': [row],
        });
        expect(upload.items.single.quantity, 600);
        expect(upload.items.single.uom, 'Doz');
      }
    });
  });

  group('Customer and Item links', () {
    test('a linked upload: the new Delivery Note is for the record', () {
      final upload = PosUpload.fromJson({
        'customer': 'acme  trading',
        'customer_link': 'ACME Trading LLC',
      });
      expect(upload.customer, 'acme  trading');
      expect(upload.customerLink, 'ACME Trading LLC');
      expect(upload.customerUnmatched, isFalse);
      expect(upload.deliveryCustomer, 'ACME Trading LLC');
    });

    test('an unmatched upload keeps its imported name for the note', () {
      for (final link in [null, '', '  ']) {
        final upload = PosUpload.fromJson({
          'customer': 'Walk-in 42',
          'customer_link': link,
        });
        expect(upload.customerLink, isNull);
        expect(upload.customerUnmatched, isTrue);
        expect(upload.deliveryCustomer, 'Walk-in 42');
      }
    });

    test('a site without the field: nothing is unmatched', () {
      final upload = PosUpload.fromJson({'customer': 'ACME Trading LLC'});
      expect(upload.customerLink, isNull);
      expect(upload.customerUnmatched, isFalse);
      expect(upload.deliveryCustomer, 'ACME Trading LLC');
    });

    test('item_code is read when set, null otherwise', () {
      expect(
        PosUploadItem.fromJson({'item_name': 'BELTS X', 'item_code': '1000001'})
            .itemCode,
        '1000001',
      );
      expect(PosUploadItem.fromJson({'item_name': 'BELTS X'}).itemCode, isNull);
      expect(
        PosUploadItem.fromJson({'item_name': 'BELTS X', 'item_code': ''})
            .itemCode,
        isNull,
      );
    });
  });
}
