import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_grouping.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_fields.dart';

void main() {
  // Canned query_report.run message with all four statuses (keyed rows).
  const message = {
    'columns': [
      {'fieldname': 'status', 'label': 'Status'},
      {'fieldname': 'ref_code', 'label': 'Customer Code'},
      {'fieldname': 'item_code', 'label': 'Item Code'},
    ],
    'result': [
      {'status': 'New', 'ref_code': '5067101', 'item_code': '2001272',
       'dn_item': 'STRAPS T/X', 'upload_item': 'STRAP TX', 'customer': 'MBT'},
      {'status': 'Already mapped', 'ref_code': '5067102', 'item_code': '2001273',
       'dn_item': 'BELTS PU', 'upload_item': 'BELT PU', 'customer': 'MBT'},
      {'status': 'No delivery line', 'ref_code': '5067103', 'item_code': null,
       'dn_item': null, 'upload_item': 'WALLETS COW', 'customer': null},
      {'status': 'No code', 'ref_code': null, 'item_code': null,
       'dn_item': null, 'upload_item': 'CARD CASE', 'customer': null},
    ],
  };

  group('parseRows', () {
    test('returns empty for null / wrong-shape message', () {
      expect(PosDnItemRateController.parseRows(null), isEmpty);
      expect(PosDnItemRateController.parseRows({'result': 'x'}), isEmpty);
    });

    test('parses keyed (list-of-maps) rows', () {
      final rows = PosDnItemRateController.parseRows(message);
      expect(rows.length, 4);
      expect(rows.first['ref_code'], '5067101');
    });

    test('parses positional (list-of-lists) rows by zipping column fieldnames',
        () {
      final rows = PosDnItemRateController.parseRows(const {
        'columns': [
          {'fieldname': 'status'},
          {'fieldname': 'ref_code'},
          {'fieldname': 'item_code'},
        ],
        'result': [
          ['New', '5067101', '2001272'],
        ],
      });
      expect(rows.single['status'], 'New');
      expect(rows.single['item_code'], '2001272');
    });
  });

  group('statusCounts', () {
    test('counts each status', () {
      final rows = PosDnItemRateController.parseRows(message);
      final c = PosDnItemRateController.statusCounts(rows);
      expect(c[PosDnItemRateController.statusNew], 1);
      expect(c[PosDnItemRateController.statusMapped], 1);
      expect(c[PosDnItemRateController.statusNoDelivery], 1);
      expect(c[PosDnItemRateController.statusNoCode], 1);
    });
  });

  group('applyFilters', () {
    final rows = PosDnItemRateController.parseRows(message);

    test('ALL + empty query returns everything', () {
      expect(PosDnItemRateController.applyFilters(rows, 'ALL', ''), rows);
    });

    test('status filter matches exactly', () {
      final out =
          PosDnItemRateController.applyFilters(rows, 'No delivery line', '');
      expect(out.single['ref_code'], '5067103');
    });

    test('text query is case-insensitive across code/item/customer fields', () {
      expect(
          PosDnItemRateController.applyFilters(rows, 'ALL', 'straps').length, 1);
      expect(PosDnItemRateController.applyFilters(rows, 'ALL', '5067102')
          .single['status'], 'Already mapped');
      expect(PosDnItemRateController.applyFilters(rows, 'ALL', 'mbt').length, 2);
    });

    test('status filter and query compose', () {
      expect(
        PosDnItemRateController.applyFilters(rows, 'New', 'wallets'),
        isEmpty,
      );
    });
  });

  group('defaultFromDate', () {
    test('is 30 days before now, yyyy-MM-dd zero-padded', () {
      expect(PosDnItemRateController.defaultFromDate(DateTime(2026, 7, 3)),
          '2026-06-03');
      expect(PosDnItemRateController.defaultFromDate(DateTime(2026, 1, 5)),
          '2025-12-06');
    });
  });

  group('parseRows drops the server total row', () {
    test('keeps only the four known statuses', () {
      final rows = PosDnItemRateController.parseRows(const {
        'columns': [
          {'fieldname': 'status'},
          {'fieldname': 'ref_code'},
        ],
        'result': [
          {'status': 'New', 'ref_code': '1'},
          {'status': 'No code', 'ref_code': null},
          {'status': 'Total', 'ref_code': null},          // add_total_row
          {'status': '', 'ref_code': null},               // stray blank
        ],
      });
      expect(rows.length, 2);
      expect(rows.map((r) => r['status']), ['New', 'No code']);
    });
  });

  group('attachImages', () {
    const rows = [
      {'item_code': 'A'},
      {'item_code': 'B'},
      {'item_code': ''},
    ];

    test('prefixes relative paths with base (one trailing slash trimmed)', () {
      final out = PosDnItemRateController.attachImages(
        rows, {'A': '/files/a.jpg'}, 'https://erp.example.com/');
      expect(out[0]['item_image'], 'https://erp.example.com/files/a.jpg');
    });

    test('keeps http URLs as-is and leaves un-imaged rows unchanged', () {
      final out = PosDnItemRateController.attachImages(
        rows, {'A': 'https://cdn/x.png'}, 'https://erp.example.com');
      expect(out[0]['item_image'], 'https://cdn/x.png');
      expect(out[1].containsKey('item_image'), isFalse);
      expect(out[2].containsKey('item_image'), isFalse);
    });

    test('empty imgMap returns rows unchanged', () {
      final out = PosDnItemRateController.attachImages(rows, {}, 'https://x');
      expect(out, same(rows));
    });
  });

  group('absoluteImages', () {
    test('prefixes relative paths, keeps http URLs and rows without image', () {
      const rows = <Map<String, dynamic>>[
        {'item_code': 'A', 'item_image': '/private/files/a.jpg'},
        {'item_code': 'B', 'item_image': 'https://cdn/x.png'},
        {'item_code': 'C', 'item_image': null},
        {'item_code': 'D', 'item_image': ''},
      ];
      final out = PosDnItemRateController.absoluteImages(
        rows, 'https://erp.example.com/');
      expect(out[0]['item_image'],
          'https://erp.example.com/private/files/a.jpg');
      expect(out[1]['item_image'], 'https://cdn/x.png');
      expect(out[2], same(rows[2]));
      expect(out[3], same(rows[3]));
    });
  });

  group('server columns', () {
    final oldColumns = decodePosColumns(const [
      {'fieldname': 'status', 'label': 'Status'},
      {'fieldname': 'item_group', 'label': 'Item Group'},
    ]);
    final newColumns = decodePosColumns(const [
      {'fieldname': 'status', 'label': 'Status'},
      {'fieldname': 'item_image', 'label': 'Picture'},
      {'fieldname': 'variant_of', 'label': 'Template'},
      {'fieldname': 'item_group', 'label': 'Item Group'},
    ]);

    test('posHasColumn reads the column list', () {
      expect(posHasColumn(null, 'item_image'), isFalse);
      expect(posHasColumn(oldColumns, 'item_image'), isFalse);
      expect(posHasColumn(newColumns, 'item_image'), isTrue);
    });

    test('Fields lists both, visible, under the server captions', () {
      final definition = posFieldsFor(newColumns);
      expect(definition.fields.map((f) => f.key),
          ['item_image', 'variant_of', 'item_group']);
      expect(definition.fields.every((f) => f.defaultVisible), isTrue);
      expect(definition.label('item_image'), 'Picture');
      expect(definition.label('variant_of'), 'Template');
    });

    test('an older script keeps Item Image but not Variant Of', () {
      expect(posFieldsFor(oldColumns).fields.map((f) => f.key),
          ['item_image', 'item_group']);
      expect(posFieldsFor(oldColumns).label('item_image'), 'Item Image');
    });

    test('Variant Of is a group-by option only with its column', () {
      for (final columns in [null, oldColumns]) {
        expect(PosDnItemRateController.groupFieldsFor(columns),
            isNot(contains(PosDnGroupField.variantOf)));
      }
      expect(PosDnItemRateController.groupFieldsFor(newColumns),
          PosDnGroupField.values);
    });
  });

  test('text query matches variant_of', () {
    const rows = <Map<String, dynamic>>[
      {'status': 'New', 'item_code': 'A-1', 'variant_of': 'TPL-A'},
      {'status': 'New', 'item_code': 'B', 'variant_of': null},
    ];
    expect(
      PosDnItemRateController.applyFilters(rows, 'ALL', 'tpl-a')
          .single['item_code'],
      'A-1',
    );
  });

  group('sumTotals', () {
    test('sums qty columns and counts rows, ignoring rate and null/dash', () {
      final t = PosDnItemRateController.sumTotals(const [
        {'upload_qty': 84, 'upload_rate': 140, 'dn_qty': 12},
        {'upload_qty': 12, 'upload_rate': 360, 'dn_qty': 12},
        {'upload_qty': null, 'upload_rate': '—', 'dn_qty': '—'},
      ]);
      expect(t['count'], 3);
      expect(t['pos_qty'], 96);
      expect(t['dn_qty'], 24);
      expect(t.containsKey('pos_rate'), isFalse); // rate is never summed
    });
  });
}
