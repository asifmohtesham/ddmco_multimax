import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';

// The cases of the Desk scripts (`erp-scripts`,
// `delivery-note-pos-check/tests/run.cjs`), one by one. Change both.

PosUploadItem _pos(int idx, double qty) => PosUploadItem.fromJson({
  'idx': idx,
  'stock_qty': qty,
  'stock_uom': 'Nos',
  'uom': 'Doz',
  'conversion_factor': 12,
});

DeliveryNoteItem _row(
  String name,
  int serial,
  double qty, {
  String group = 'Wallets',
  String uom = 'Nos',
  String stockUom = 'Nos',
  double? stockQty,
}) => DeliveryNoteItem.fromJson({
  'name': name,
  'item_code': name,
  'item_group': group,
  'custom_invoice_serial_number': '$serial',
  'qty': qty,
  'uom': uom,
  'stock_uom': stockUom,
  'stock_qty': stockQty ?? qty,
  'conversion_factor': (stockQty ?? qty) / qty,
});

PackingSlipRow _slip(
  String name,
  int docstatus,
  int caseNo,
  String row,
  double qty,
) => PackingSlipRow.fromJson({
  'name': name,
  'docstatus': docstatus,
  'from_case_no': caseNo,
  'to_case_no': caseNo,
  'dn_detail': row,
  'qty': qty,
});

PackingOverview _overview(
  List<PosUploadItem> lines,
  List<DeliveryNoteItem> rows, {
  List<PackingSlipRow>? slips = const [],
  int docstatus = 0,
}) => PackingOverview.compute(
  posItems: lines,
  noteItems: rows,
  slips: slips,
  noteDocstatus: docstatus,
);

PosUpload _order(String status, {String name = 'KA-1', String? reason}) =>
    PosUpload.fromJson({
      'name': name,
      'status': status,
      'creation': '2026-12-01 09:05:00.123456',
      'custom_return_reason': reason,
    });

const _went = OrderHistory(pickedUp: false);

void main() {
  test('percent: 100 only when complete, never 0 once started', () {
    expect(
      [
        for (final (part, whole) in [
          (0.0, 10.0),
          (1.0, 9420.0),
          (9390.0, 9420.0),
          (9420.0, 9420.0),
          (9500.0, 9420.0),
          (5.0, 0.0),
        ])
          stagePercent(part, whole),
      ],
      [0, 1, 99, 100, 100, 0],
    );
  });

  group('quantities', () {
    DeliveryNoteItem strap(double qty) => _row('s', 1, qty, group: 'Straps');
    DeliveryNoteItem buckle(double qty) => _row('b', 1, qty, group: 'Buckles');
    DeliveryNoteItem belt(double qty) => _row('t', 1, qty, group: 'Belts');
    double picked(List<DeliveryNoteItem> rows) =>
        _overview([_pos(1, 60)], rows).picked;

    test('straps without their buckles count half', () {
      expect(picked([strap(60)]), 30);
      expect(picked([strap(60), buckle(40)]), 50);
      expect(picked([strap(60), buckle(60)]), 60);
      expect(picked([strap(60), buckle(90)]), 60);
      expect(picked([strap(30)]), 15);
      expect(picked([strap(20), belt(40)]), 50);
      expect(picked([belt(60)]), 60);
      expect(
        picked([_row('s', 1, 5, group: 'Straps', uom: 'Doz', stockQty: 60)]),
        30,
      );
    });

    test('nothing counts beyond its line, packing against the order', () {
      final all = _overview(
        [_pos(1, 24), _pos(2, 24)],
        [_row('a', 1, 30), _row('b', 2, 12)],
        slips: [_slip('S1', 1, 1, 'a', 50), _slip('S2', 0, 2, 'b', 6)],
      );
      expect(
        [
          all.picked,
          all.ordered,
          all.packedOfWhole,
          all.draftOfWhole,
          all.whole,
        ],
        [36, 48, 30, 6, 54],
      );
    });

    test('packing is measured against DN Qty once the note is submitted', () {
      for (final (docstatus, whole) in [(0, 48.0), (1, 24.0)]) {
        final all = _overview(
          [_pos(1, 24), _pos(2, 24)],
          [_row('a', 1, 24)],
          slips: [_slip('S1', 1, 1, 'a', 24)],
          docstatus: docstatus,
        );
        expect([all.packedOfWhole, all.whole], [24, whole]);
      }
    });

    test('what is wrong with a line', () {
      LineProblem? problem(List<DeliveryNoteItem> rows) =>
          _overview([_pos(1, 60)], rows).lines[1]!.problem;
      expect(problem([strap(60)]), LineProblem.checkBuckles);
      expect(problem([strap(60), buckle(72)]), LineProblem.checkBuckles);
      expect(problem([strap(60), buckle(60)]), isNull);
      expect(problem([strap(30), buckle(30)]), LineProblem.short);
      expect(problem([belt(72)]), LineProblem.over);
      expect(problem([buckle(60), _row('w', 9, 1)]), LineProblem.missing);
      expect(
        problem([_row('x', 1, 6, uom: 'Box', stockUom: 'Set')]),
        LineProblem.checkUom,
      );
      final line = _overview([_pos(1, 60)], [strap(30)]).lines[1]!;
      expect((line.problem, line.checkBuckles), (LineProblem.short, true));
      expect(line.difference, -30);
    });
  });

  group('stages', () {
    final line = [_pos(1, 24)];
    final rows = [_row('a', 1, 24)];
    final full = [_slip('S1', 1, 1, 'a', 24)];
    final draft = [_slip('S1', 0, 1, 'a', 12)];
    final mixed = [_slip('S1', 1, 1, 'a', 12), _slip('S2', 0, 2, 'a', 6)];

    OrderProgress draw(
      String status,
      int docstatus,
      List<PackingSlipRow>? slips, {
      OrderNote? note = const OrderNoteLoading(),
      OrderHistory? history,
      String? reason,
    }) => OrderProgress.deliveryNote(
      order: _order(status, reason: reason),
      // By default the note itself.
      note: note is OrderNoteLoading
          ? OrderDeliveryNote(name: 'DN-1', docstatus: docstatus)
          : note,
      overview: _overview(line, rows, slips: slips, docstatus: docstatus),
      history: history,
    );

    /// `grey100 red100*`: the bar of each stage, a star on the current ones.
    String short(OrderProgress progress) => [
      for (final stage in progress.stages)
        (stage.skipped
                ? '-'
                : stage.fills
                      .map((fill) => '${fill.colour.name}${fill.percent}')
                      .join('+')) +
            (stage.current ? '*' : ''),
    ].join(' ');

    test('bars and current stages', () {
      expect(short(draw('Pending', 0, [], note: null)), 'grey100*      ');
      expect(short(draw('In Progress', 0, [], note: null)), 'grey100 *     ');
      expect(short(draw('In Progress', 0, [])), 'grey100 red100*     ');
      expect(
        short(draw('In Progress', 0, draft)),
        'grey100 red100* red50*    ',
      );
      expect(
        short(draw('In Progress', 0, mixed)),
        'grey100 red100* blue50+red25*    ',
      );
      expect(
        short(draw('To Deliver', 1, full)),
        'grey100 blue100 blue100 blue100*   ',
      );
      expect(
        short(draw('Out for Delivery', 1, full)),
        'grey100 blue100 blue100 blue100 blue100*  ',
      );
      expect(
        short(draw('Completed', 1, full, history: _went)),
        'grey100 blue100 blue100 blue100 blue100 blue100 green100*',
      );
      expect(short(draw('Cancelled', 0, draft)), 'grey100 grey100 grey50    ');
      expect(short(draw('Rejected', 0, [], note: null)), 'grey100      ');
    });

    test('a pick up skips Out for Delivery; without history it says so', () {
      final picked = draw(
        'Completed',
        1,
        full,
        history: const OrderHistory(pickedUp: true),
      );
      expect(
        short(picked),
        'grey100 blue100 blue100 blue100 - blue100 green100*',
      );
      expect(picked.stages[4].details, ['Picked up']);
      expect(draw('Completed', 1, full).stages[4].details, ['Not recorded']);
    });

    test('states', () {
      expect(draw('Pending', 0, draft).stages[1].state, 'Draft · 100%');
      expect(
        draw('In Progress', 0, draft).stages[1].state,
        'In Progress · 100%',
      );
      expect(draw('In Progress', 0, draft).stages[2].state, 'Draft · 50%');
      expect(draw('In Progress', 0, mixed).stages[2].details, [
        '18 of 24',
        '12 submitted · 50%',
        '2 cases',
      ]);
      expect(draw('To Deliver', 1, full).stages[2].state, 'Submitted · 100%');
      expect(
        draw('To Deliver', 1, full, reason: 'Late').stages[3].state,
        'Returned: Late',
      );
      expect(
        draw(
          'In Progress',
          0,
          [],
          note: const OrderNoteSeveral(),
        ).stages[1].state,
        'Several Delivery Notes',
      );
      // A draft slip is a draft even when it packs no line.
      expect(
        draw('In Progress', 0, [_slip('S1', 0, 1, 'gone', 5)]).stages[2].state,
        'Draft · 0%',
      );
      final unread = draw('In Progress', 0, null).stages[2];
      expect(unread.state, '');
      expect(unread.details, ['Packing Slips could not be read']);
      expect(draw('Pending', 0, []).stages[0].details, ['1 Dec 09:05']);
    });

    test('what comes next', () {
      expect(draw('In Progress', 0, full).next, 'submit the Delivery Note');
      expect(draw('In Progress', 0, draft).next, 'finish packing');
      expect(draw('In Progress', 0, []).next, 'finish packing');
      expect(
        draw('In Progress', 0, [_slip('S1', 0, 1, 'a', 24)]).next,
        'submit the Packing Slips',
      );
      expect(
        draw('In Progress', 0, [_slip('S1', 1, 1, 'a', 30)]).next,
        'check the lines',
      );
      expect(
        draw('In Progress', 0, [], note: null).next,
        'create the Delivery Note',
      );
      final waiting = draw('To Deliver', 1, full);
      expect((waiting.step, waiting.next), (4, 'Out for Delivery'));
    });

    test('contradictions', () {
      expect(draw('Cancelled', 0, draft).warning, 'This order is Cancelled.');
      expect(
        draw('In Progress', 1, full).warning,
        contains('still In Progress'),
      );
      expect(
        draw('Delivered', 0, [], note: null).warning,
        contains('no submitted Delivery Note'),
      );
      expect(
        draw('To Deliver', 0, draft).warning,
        contains('DN-1 is still a draft'),
      );
      for (final (status, docstatus, slips) in [
        ('Pending', 0, <PackingSlipRow>[]),
        ('In Progress', 0, draft),
        ('To Deliver', 1, full),
        ('Completed', 1, full),
      ]) {
        expect(draw(status, docstatus, slips).warning, '', reason: status);
      }
    });

    test('without a note there are no slips to wait for', () {
      final progress = OrderProgress.deliveryNote(
        order: _order('In Progress'),
        note: null,
        packingLoading: true,
      );
      expect(progress.next, 'create the Delivery Note');
    });

    test('nothing is claimed about what is not read yet', () {
      for (final note in const [OrderNoteLoading(), OrderNoteUnread()]) {
        for (final status in ['In Progress', 'To Deliver']) {
          final progress = OrderProgress.deliveryNote(
            order: _order(status),
            note: note,
          );
          expect((progress.warning, progress.next), ('', ''));
          expect(progress.stages[1].state, '');
          expect(progress.stages[1].details, hasLength(1));
        }
      }
      final slips = OrderProgress.deliveryNote(
        order: _order('In Progress'),
        note: const OrderDeliveryNote(name: 'DN-1', docstatus: 0),
        overview: _overview(line, rows, slips: null),
        packingLoading: true,
      );
      expect(slips.stages[1].state, 'In Progress · 100%');
      expect(slips.stages[2].details, ['Loading…']);
      expect(slips.next, '');
    });

    test('an order that a Stock Entry delivers', () {
      List<(String, bool)> states(
        String status,
        int? docstatus, {
        bool read = true,
      }) => [
        for (final stage in OrderProgress.stockEntry(
          order: _order(status, name: 'MX-1'),
          docstatus: docstatus,
          read: read,
        ).stages)
          (stage.fills.firstOrNull?.colour.name ?? '', stage.current),
      ];
      expect(states('Pending', null), [
        ('grey', true),
        ('', false),
        ('', false),
      ]);
      expect(states('In Progress', 0), [
        ('grey', false),
        ('red', true),
        ('', false),
      ]);
      const completed = [('grey', false), ('blue', false), ('green', true)];
      expect(states('Completed', 1), completed);
      expect(states('Completed', null, read: false), completed);
    });
  });

  group('history', () {
    Map<String, dynamic> version(
      String creation,
      String from,
      String to, [
      String? action,
    ]) => {
      'creation': creation,
      'data': jsonEncode({
        'changed': [
          ['status', from, to],
        ],
        if (action != null)
          'updater_reference': {
            'pos_delivery': {'action': action},
          },
      }),
    };
    OrderHistory read(List<Object?> versions, [List<String> logs = const []]) =>
        OrderHistory.fromDocinfo({
          'versions': versions,
          'workflow_logs': [
            for (final (index, content) in logs.indexed)
              {'creation': '2026-12-0${index + 1}', 'content': content},
          ],
        });
    final picked = version(
      '2026-12-03 10:00:00',
      'To Deliver',
      'Delivered',
      'Pick up',
    );

    test('times and a pick up', () {
      final history = read([
        version('2026-12-02 09:00:00', 'In Progress', 'To Deliver'),
        picked,
      ]);
      expect(history.times, {
        'Delivered': '2026-12-03 10:00:00',
        'To Deliver': '2026-12-02 09:00:00',
      });
      expect(history.pickedUp, isTrue);
    });

    test('the latest delivery counts', () {
      expect(
        read([
          picked,
          version(
            '2026-12-04 10:00:00',
            'Delivered',
            'To Deliver',
            'Undo Pick up',
          ),
          version(
            '2026-12-06 10:00:00',
            'Out for Delivery',
            'Delivered',
            'Delivered',
          ),
        ]).pickedUp,
        isFalse,
      );
      expect(
        read([], ['POS delivery · Pick up · Collected by: A']).pickedUp,
        isTrue,
      );
      expect(
        read([], [
          'POS delivery · Pick up · x',
          'POS delivery · Undo Pick up · x',
          'POS delivery · Delivered · x',
        ]).pickedUp,
        isFalse,
      );
    });

    test('nothing readable', () {
      expect(OrderHistory.fromDocinfo(null).pickedUp, isNull);
      expect(read([]).pickedUp, isNull);
      expect(
        read([
          {'creation': '2026-12-01', 'data': null},
          {'creation': '2026-12-01', 'data': '{'},
          'text',
        ]).pickedUp,
        isNull,
      );
    });
  });
}
