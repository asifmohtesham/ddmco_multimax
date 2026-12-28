import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';

// The first group is `shared_tests` of erp-scripts
// `delivery-note-pos-check/tests/run.cjs`, case by case. Keep both in step.

PosUploadItem _pos(int idx, double qty, {String? stockUom = 'Nos'}) =>
    PosUploadItem.fromJson({
      'idx': idx,
      'item_name': 'Line $idx',
      'stock_qty': qty,
      'stock_uom': stockUom,
      'uom': 'Doz',
      'conversion_factor': 12,
    });

DeliveryNoteItem _row(
  String name,
  int serial,
  double qty, [
  Map<String, dynamic> more = const {},
]) => DeliveryNoteItem.fromJson({
  'name': name,
  'idx': 1,
  'item_code': name,
  'item_group': 'Wallets',
  'custom_invoice_serial_number': serial,
  'qty': qty,
  'uom': 'Nos',
  'stock_uom': 'Nos',
  'stock_qty': qty,
  'conversion_factor': 1,
  'packed_qty': 0,
  ...more,
});

PackingSlipRow _slip(
  String name,
  int docstatus,
  int from,
  String? dnDetail,
  double qty, [
  int? to,
]) => PackingSlipRow.fromJson({
  'name': name,
  'docstatus': docstatus,
  'from_case_no': from,
  'to_case_no': to ?? from,
  'dn_detail': dnDetail,
  'qty': qty,
});

PackingOverview _pack(
  List<PosUploadItem> pos,
  List<DeliveryNoteItem> rows,
  List<PackingSlipRow>? slips, [
  int docstatus = 1,
]) => PackingOverview.compute(
  posItems: pos,
  noteItems: rows,
  slips: slips,
  noteDocstatus: docstatus,
);

void main() {
  group('as the Desk calculation', () {
    test('submitted slips are packed, by line and in total', () {
      final p = _pack(
        [_pos(1, 24), _pos(2, 48)],
        [_row('a', 1, 12), _row('b', 1, 12), _row('c', 2, 48)],
        [
          _slip('S1', 1, 1, 'a', 12),
          _slip('S1', 1, 1, 'b', 12),
          _slip('S2', 1, 2, 'c', 48),
        ],
      );
      expect(p.lines[1]!.packed, 24);
      expect(p.lines[1]!.cases, [1]);
      expect(p.lines[1]!.status, PackingStatus.packed);
      expect(p.summary, 'Packed 72 of 72 · 2 Cases');
      expect(p.status, PackingStatus.packed);
      expect(p.slipNames, ['S1', 'S2']);
    });

    test('draft slips are shown apart while the note is a draft', () {
      final p = _pack([_pos(1, 24)], [_row('a', 1, 24)], [
        _slip('S1', 0, 1, 'a', 12),
      ], 0);
      expect((p.packed, p.draft, p.status), (0, 12, PackingStatus.packing));
      expect(p.summary, 'Packed 0 of 24 · 12 in Draft Packing Slips · 1 Case');
    });

    test(
      'draft slips of a submitted note are ignored and counted as ignored',
      () {
        final p = _pack([_pos(1, 24)], [_row('a', 1, 24)], [
          _slip('S1', 1, 1, 'a', 24),
          _slip('S2', 0, 2, 'a', 24),
        ]);
        expect((p.packed, p.draft, p.ignoredDrafts), (24, 0, 1));
        expect(p.cases, [1]);
        expect(p.status, PackingStatus.packed);
      },
    );

    test('part packed is orange, over is red', () {
      expect(
        _pack([_pos(1, 24)], [_row('a', 1, 24)], [
          _slip('S1', 1, 1, 'a', 12),
        ]).status,
        PackingStatus.partPacked,
      );
      expect(
        _pack([_pos(1, 24)], [_row('a', 1, 24)], [
          _slip('S1', 1, 1, 'a', 24),
          _slip('S2', 0, 2, 'a', 12),
        ], 0).status,
        PackingStatus.over,
      );
    });

    test('one line over and one short is never packed', () {
      final p = _pack(
        [_pos(1, 12), _pos(2, 12)],
        [_row('a', 1, 12), _row('b', 2, 12)],
        [_slip('S1', 1, 1, 'a', 18), _slip('S1', 1, 1, 'b', 6)],
      );
      expect((p.packed, p.total, p.status), (24, 24, PackingStatus.over));
    });

    test('buckles are left out as in DN Qty, unless they are the goods', () {
      final buckle = _row('k', 1, 12, {'item_group': 'Buckles'});
      final p = _pack([_pos(1, 12)], [_row('a', 1, 12), buckle], [
        _slip('S1', 1, 1, 'a', 12),
        _slip('S1', 1, 1, 'k', 12),
      ]);
      expect((p.packed, p.total, p.unmatchedRows), (12, 12, 0));
      expect(
        _pack([_pos(1, 12)], [buckle], [_slip('S1', 1, 1, 'k', 12)]).packed,
        12,
      );
    });

    test('a range counts every case and its quantity once', () {
      final p = _pack([_pos(1, 48)], [_row('a', 1, 48)], [
        _slip('S1', 1, 3, 'a', 48, 6),
      ]);
      expect(p.packed, 48);
      expect(p.cases, [3, 4, 5, 6]);
    });

    test('gaps in case numbers are not counted', () {
      final p = _pack([_pos(1, 24)], [_row('a', 1, 24)], [
        _slip('S1', 1, 1, 'a', 12),
        _slip('S2', 1, 5, 'a', 12),
      ]);
      expect(p.summary, 'Packed 24 of 24 · 2 Cases');
    });

    test("a row in dozens is converted to the line's pieces", () {
      final p = _pack(
        [_pos(1, 24)],
        [
          _row('a', 1, 2, {
            'uom': 'Doz',
            'stock_qty': 24,
            'conversion_factor': 12,
          }),
        ],
        [_slip('S1', 1, 1, 'a', 1)],
      );
      expect((p.packed, p.status), (12, PackingStatus.partPacked));
    });

    test('an unclear UOM shows no packed figure', () {
      final p = _pack(
        [_pos(1, 24)],
        [
          _row('a', 1, 2, {'uom': 'Box', 'stock_uom': 'Box'}),
        ],
        [_slip('S1', 1, 1, 'a', 1)],
      );
      expect(p.lines[1]!.unclear, isTrue);
    });

    test('two slips on one case, and a slip row without its note row', () {
      final p = _pack([_pos(1, 24)], [_row('a', 1, 24)], [
        _slip('S1', 0, 1, 'a', 12),
        _slip('S2', 0, 1, 'a', 12),
        _slip('S2', 0, 1, 'gone', 5),
      ], 0);
      expect(p.cases, [1]);
      expect(p.sharedCases, [1]);
      expect(p.unmatchedRows, 1);
      expect(p.notes, [
        'On more than one Packing Slip: case 1.',
        'Packing Slip rows that match no Delivery Note row: 1.',
      ]);
    });

    test('without access to slips, packed_qty is used, cases are unknown', () {
      final p = _pack(
        [_pos(1, 24)],
        [
          _row('a', 1, 24, {'packed_qty': 24}),
        ],
        null,
      );
      expect(p.summary, 'Packed 24 of 24');
      expect(p.status, PackingStatus.packed);
      expect(p.hasNoSlips, isFalse);
    });

    test('a note without slips says so', () {
      final p = _pack([_pos(1, 24)], [_row('a', 1, 24)], []);
      expect(p.summary, 'No Packing Slips');
      expect(p.hasNoSlips, isTrue);
    });

    test('case ranges are compact', () {
      expect(PackingOverview.ranges([1, 2, 3, 7, 9, 10]), '1–3, 7, 9–10');
      expect(PackingOverview.ranges([]), '');
    });
  });

  test('cancelled slips never count', () {
    final p = _pack([_pos(1, 24)], [_row('a', 1, 24)], [
      _slip('S1', 2, 1, 'a', 24),
    ], 0);
    expect(p.hasNoSlips, isTrue);
  });

  test('a belt line holding only its buckle has nothing on the note', () {
    final p = _pack(
      [_pos(1, 12), _pos(2, 12)],
      [
        _row('k', 1, 12, {'item_group': 'Buckles'}),
        _row('b', 2, 12),
      ],
      [_slip('S1', 1, 1, 'k', 12)],
    );
    expect(p.lines[1]!.onNote, isFalse);
    expect(p.lines[1]!.dnQty, 0);
    expect(p.lines[2]!.onNote, isTrue);
  });

  test('case labels', () {
    String? label(List<PackingSlipRow> slips) =>
        _pack([_pos(1, 48)], [_row('a', 1, 48)], slips).lines[1]!.casesLabel;
    expect(label([]), isNull);
    expect(label([_slip('S1', 1, 2, 'a', 1)]), 'Case 2');
    expect(label([_slip('S1', 1, 1, 'a', 1, 4)]), '4 cases: 1–4');
  });

  test('a line names each slip holding it, with the slip\'s quantity', () {
    final p = _pack(
      [_pos(1, 120), _pos(2, 60)],
      [_row('a', 1, 120), _row('b', 2, 60)],
      [
        _slip('S2', 0, 2, 'a', 40),
        _slip('S1', 1, 1, 'a', 80),
        _slip('S2', 0, 2, 'b', 60),
        _slip('S3', 0, 3, 'b', 0, 6),
      ],
      0,
    );
    expect(
      [for (final s in p.lines[1]!.slips) (s.cases.join(' '), s.qty, s.draft)],
      [
        ('1', 80.0, false),
        ('2', 40.0, true),
      ],
    );
    // A slip of several cases has one quantity for all of them.
    expect(
      [for (final s in p.lines[2]!.slips) (s.cases.join(' '), s.qty)],
      [
        ('2', 60.0),
        ('3 4 5 6', 0.0),
      ],
    );
    expect(p.notStarted, 0);
  });

  test('a line over its DN Qty does not hide one that is short', () {
    final p = _pack(
      [_pos(1, 24), _pos(2, 24)],
      [_row('a', 1, 24), _row('b', 2, 24)],
      [_slip('S1', 1, 1, 'a', 36)],
      0,
    );
    expect(p.status, PackingStatus.over);
    expect((p.packed, p.draft, p.total, p.notStarted), (36, 0, 48, 24));
  });

  test('a row reports its own packed and draft quantity', () {
    final rows = [_row('a', 1, 24), _row('b', 1, 24)];
    final slips = [_slip('S1', 1, 1, 'a', 10), _slip('S2', 0, 2, 'a', 6)];
    final p = _pack([_pos(1, 48)], rows, slips, 0);
    expect(p.ofRow(rows[0]), (packed: 10.0, draft: 6.0));
    expect(p.ofRow(rows[1]), (packed: 0.0, draft: 0.0));
  });

  test('POS lines without a UOM, and unsaved rows without one, are compared '
      'as they are', () {
    final unsaved = DeliveryNoteItem(
      itemCode: 'X',
      qty: 12,
      rate: 0,
      customInvoiceSerialNumber: '1',
    );
    final p = _pack(
      [_pos(1, 24, stockUom: null), _pos(2, 12)],
      [
        _row('a', 1, 12, {'uom': 'Box', 'stock_uom': 'Box'}),
        unsaved.copyWith(customInvoiceSerialNumber: '2'),
      ],
      [],
    );
    expect(p.lines[1]!.unclear, isFalse);
    expect(p.lines[2]!.dnQty, 12);
  });

  test('an unsaved quantity replaces the saved stock quantity', () {
    final p = _pack([_pos(1, 24)], [_row('a', 1, 24).copyWith(qty: 6)], []);
    expect(p.lines[1]!.dnQty, 6);
  });
}
