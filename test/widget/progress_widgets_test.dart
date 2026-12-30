import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/shared/pos_upload/item_group_card.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';
import 'package:multimax/main.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

DeliveryNoteItem _row(String name, double qty, [String group = 'Wallets']) =>
    DeliveryNoteItem.fromJson({
      'name': name,
      'item_code': name,
      'item_group': group,
      'custom_invoice_serial_number': '1',
      'qty': qty,
      'uom': 'Nos',
      'stock_uom': 'Nos',
      'stock_qty': qty,
      'conversion_factor': 1,
    });

PackingSlipRow _slip(
  String name,
  int docstatus,
  int from,
  double qty, [
  int? to,
]) => PackingSlipRow.fromJson({
  'name': name,
  'docstatus': docstatus,
  'from_case_no': from,
  'to_case_no': to ?? from,
  'dn_detail': 'a',
  'qty': qty,
});

/// One line, of [ordered] pieces.
PackingOverview _overview(
  double ordered,
  List<DeliveryNoteItem> rows,
  List<PackingSlipRow>? slips, {
  int docstatus = 0,
}) => PackingOverview.compute(
  posItems: [
    PosUploadItem.fromJson({
      'idx': 1,
      'stock_qty': ordered,
      'stock_uom': 'Nos',
    }),
  ],
  noteItems: rows,
  slips: slips,
  noteDocstatus: docstatus,
);

LineProgressBars _bars(
  double ordered,
  List<DeliveryNoteItem> rows,
  List<PackingSlipRow>? slips, {
  int docstatus = 0,
  VoidCallback? onSlipsTap,
}) {
  final overview = _overview(ordered, rows, slips, docstatus: docstatus);
  return LineProgressBars(
    line: overview.lines[1]!,
    overview: overview,
    noteDocstatus: docstatus,
    onSlipsTap: onSlipsTap,
  );
}

OrderProgress _progress(
  String status,
  int docstatus,
  List<PackingSlipRow>? slips, {
  String? reason,
  double picked = 960,
}) => OrderProgress.deliveryNote(
  order: PosUpload.fromJson({
    'name': 'KA-1',
    'status': status,
    'creation': '2026-12-01 09:05:00',
    'custom_return_reason': reason,
  }),
  note: OrderDeliveryNote(name: 'MAT-DN-2026-01347', docstatus: docstatus),
  overview: _overview(1560, [_row('a', picked)], slips, docstatus: docstatus),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  double width = 360,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark
          ? buildAppTheme(AppScheme.dark, Brightness.dark)
          : buildAppTheme(AppScheme.light, Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 1600),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pump();
}

/// The texts of [T], in order.
List<String> _texts<T extends Widget>(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: find.byType(T), matching: find.byType(Text)),
  ))
    text.data ?? text.textSpan!.toPlainText(),
];

/// The colour and width of the filled parts of each bar.
List<List<(Color, int)>> _fills(WidgetTester tester) => [
  for (final bar in tester.widgetList<ProgressBar>(find.byType(ProgressBar)))
    [
      for (final part in tester.widgetList<Expanded>(
        find.descendant(
          of: find.byWidget(bar),
          matching: find.byType(Expanded),
        ),
      ))
        ((part.child as ColoredBox).color, part.flex),
    ],
];

void main() {
  final states = <String, OrderProgress>{
    'draft': _progress('In Progress', 0, [
      _slip('S1', 1, 1, 480),
      _slip('S2', 0, 2, 120),
    ]),
    'returned': _progress('To Deliver', 1, [
      _slip('S1', 1, 1, 960),
    ], reason: 'Rejected by customer'),
    'contradiction': _progress('Delivered', 0, null),
    'completed': _progress('Completed', 1, [_slip('S1', 1, 1, 960)]),
    'cancelled': _progress('Cancelled', 0, []),
  };

  for (final brightness in Brightness.values) {
    group(brightness.name, () {
      for (final MapEntry(key: name, value: progress) in states.entries) {
        for (final (kind, widget) in [
          ('card', OrderProgressCard(progress: progress)),
          ('steps', OrderSteps(progress: progress)),
          ('stepper', OrderStepper(progress: progress)),
          ('wide card', OrderProgressCard(progress: progress, wide: true)),
        ])
          testWidgets('$name is readable and fits, $kind', (tester) async {
            final shown = find.byWidget(widget);
            for (final (width, scale) in [
              (856.0, 1.0),
              (360.0, 1.0),
              (320.0, 2.0),
            ]) {
              await _pump(
                tester,
                widget,
                brightness: brightness,
                width: width,
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
            }
            final surface = Theme.of(tester.element(shown)).colorScheme.surface;
            for (final text in tester.widgetList<RichText>(
              find.descendant(
                of: shown,
                matching: find.byWidgetPredicate(
                  // Not the marks: their icons say nothing the text does not.
                  (widget) =>
                      widget is RichText &&
                      widget.text.style?.fontFamily != 'MaterialIcons',
                ),
              ),
            )) {
              text.text.visitChildren((span) {
                final ink = span.style?.color;
                if (span is TextSpan && span.text != null && ink != null) {
                  expect(
                    _contrast(ink, surface),
                    greaterThanOrEqualTo(4.5),
                    reason: '"${span.text}"',
                  );
                }
                return true;
              });
            }
          });
      }

      testWidgets('a line fits a narrow screen with large text', (
        tester,
      ) async {
        await _pump(
          tester,
          ItemGroupCard(
            isExpanded: false,
            serialNo: 4,
            itemName: 'BELTS CASUAL 40MM',
            rate: 0,
            totalQty: 2400,
            scannedQty: 1200,
            onToggle: () {},
            progress: _bars(
              2400,
              [_row('a', 1200, 'Straps')],
              [
                for (var no = 1; no < 40; no += 2)
                  _slip('S$no', no % 3 == 0 ? 0 : 1, no, 90),
              ],
              onSlipsTap: () {},
            ),
            children: const [],
          ),
          brightness: brightness,
          width: 320,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('the stages of an order in the making', (tester) async {
    await _pump(tester, OrderProgressCard(progress: states['draft']!));
    expect(_texts<OrderProgressCard>(tester), [
      'Order Progress',
      'Step 3 of 7',
      '✓ Pending',
      '1 Dec 09:05',
      'Delivery Note',
      'In Progress · 62%\n960 of 1,560',
      'Packing',
      'Draft · 38%\n600 of 1,560 · 480 submitted · 31% · 2 cases',
      'Next: finish the Delivery Note',
    ]);
    const track = AppColors.gray200;
    expect(_fills(tester), [
      [(AppColors.gray500, 100)],
      [(AppColors.red500, 62), (track, 38)],
      [(AppColors.blue500, 31), (AppColors.red500, 7), (track, 62)],
      for (var i = 0; i < 4; i++) [(track, 100)],
    ]);
  });

  testWidgets('the steps of an order in the making', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, OrderSteps(progress: states['draft']!));
    expect(_texts<OrderSteps>(tester), [
      'Pending',
      '1 Dec 09:05',
      'Delivery Note',
      'In Progress · 62%',
      '960 of 1,560',
      'Packing',
      'Draft · 38%',
      '600 of 1,560 · 480 submitted · 31% · 2 cases',
      'To Deliver',
      'Out for Delivery',
      'Delivered',
      'Completed',
    ]);
    // A bar only where something is under way.
    expect(_fills(tester), [
      [(AppColors.red500, 62), (AppColors.gray200, 38)],
      [(AppColors.blue500, 31), (AppColors.red500, 7), (AppColors.gray200, 62)],
    ]);
    for (final label in [
      'Done\nPending\n1 Dec 09:05',
      'Under way\nDelivery Note\nIn Progress · 62%\n960 of 1,560',
      'Not started\nTo Deliver',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    semantics.dispose();
  });

  testWidgets('the steps of a finished order', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, OrderSteps(progress: states['completed']!));
    // Nothing is under way, so no bar, and the last mark is a tick.
    expect(find.bySemanticsLabel('Done\nCompleted'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Under way')), findsNothing);
    expect(find.byType(ProgressBar), findsNothing);
    semantics.dispose();
  });

  testWidgets('the stages next to each other', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, OrderStepper(progress: states['draft']!), width: 1600);
    expect(_texts<OrderStepper>(tester), [
      'Pending',
      '1 Dec 09:05',
      'Delivery Note',
      'In Progress · 62%',
      '960 of 1,560',
      'Packing',
      'Draft · 38%',
      '600 of 1,560 · 480 submitted · 31% · 2 cases',
      'To Deliver',
      'Out for Delivery',
      'Delivered',
      'Completed',
    ]);
    expect(_fills(tester), [
      [(AppColors.red500, 62), (AppColors.gray200, 38)],
      [(AppColors.blue500, 31), (AppColors.red500, 7), (AppColors.gray200, 62)],
    ]);
    for (final label in [
      'Done\nPending\n1 Dec 09:05',
      'Under way\nDelivery Note\nIn Progress · 62%\n960 of 1,560',
      'Not started\nTo Deliver',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    await _pump(
      tester,
      OrderStepper(progress: states['completed']!),
      width: 1600,
    );
    expect(find.bySemanticsLabel('Done\nCompleted'), findsOneWidget);
    // A cancelled order is not under way, and nothing of it is ticked off.
    await _pump(
      tester,
      OrderStepper(progress: states['cancelled']!),
      width: 1600,
    );
    expect(find.bySemanticsLabel(RegExp('Under way|Done')), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
    semantics.dispose();
  });

  testWidgets('a contradiction is a warning, not a next step', (tester) async {
    await _pump(tester, OrderProgressCard(progress: states['contradiction']!));
    expect(
      find.text(
        'This order is Delivered, but Delivery Note MAT-DN-2026-01347 is '
        'still a draft.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Next'), findsNothing);
  });

  group('a line', () {
    Future<List<String>> texts(
      WidgetTester tester,
      LineProgressBars bars,
    ) async {
      await _pump(tester, bars);
      // A pill fades into the next one.
      await tester.pumpAndSettle();
      return _texts<LineProgressBars>(tester);
    }

    final whole = [_row('a', 24)];

    testWidgets('draft and submitted slips', (tester) async {
      expect(
        await texts(
          tester,
          _bars(24, whole, [_slip('S1', 1, 1, 12), _slip('S2', 0, 2, 6)]),
        ),
        [
          'Delivery Note',
          '24 of 24 · 100%',
          'Packing Slips',
          '18 of 24 · 75%',
          '✓ Case #1 · 12',
          'Case #2 · 6',
        ],
      );
      expect(_fills(tester).first, [(AppColors.red500, 100)]);
      expect(_fills(tester).last.take(2), [
        (AppColors.blue500, 50),
        (AppColors.red500, 25),
      ]);
      expect(
        [
          for (final pill in tester.widgetList<StatusPill>(
            find.byType(StatusPill),
          ))
            pill.colorStatus,
        ],
        ['Submitted', 'Draft'],
      );
    });

    testWidgets('a submitted note is blue', (tester) async {
      await _pump(
        tester,
        _bars(24, whole, [_slip('S1', 1, 3, 24, 5)], docstatus: 1),
      );
      expect(_fills(tester), [
        [(AppColors.blue500, 100)],
        [(AppColors.blue500, 100)],
      ]);
      expect(find.text('✓ Cases #3–5'), findsOneWidget);
      // One that was never packed has nothing to say about packing.
      expect(await texts(tester, _bars(24, whole, [], docstatus: 1)), [
        'Delivery Note',
        '24 of 24 · 100%',
      ]);
    });

    testWidgets('problems', (tester) async {
      expect(await texts(tester, _bars(48, whole, [])), [
        'Delivery Note',
        '24 of 48 · 50%',
        'Short by 24',
        'Packing Slips',
        '0 of 48 · 0%',
      ]);
      expect(await texts(tester, _bars(12, whole, [])), contains('Over by 12'));
      expect(await texts(tester, _bars(24, [], [])), [
        'Delivery Note',
        '0 of 24 · 0%',
        'Missing',
        'Packing Slips',
        '0 of 24 · 0%',
      ]);
      expect(
        await texts(tester, _bars(24, whole, [_slip('S1', 0, 1, 36)])),
        contains('12 over DN Qty'),
      );
      expect(
        await texts(tester, _bars(24, whole, null)),
        containsAllInOrder(['Submitted Packing Slips', '0 of 24 · 0%']),
      );
    });

    for (final (name, width, scale, oneLine) in [
      ('one line', 600.0, 1.0, true),
      ('two lines when there is no room', 300.0, 2.0, false),
    ]) {
      testWidgets('captions: $name', (tester) async {
        await _pump(
          tester,
          _bars(1200, [_row('a', 1200)], null),
          width: width,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        final name = tester.getRect(find.text('Submitted Packing Slips'));
        final figures = tester.getRect(find.text('0 of 1,200 · 0%'));
        if (oneLine) {
          expect(figures.center.dy, moreOrLessEquals(name.center.dy));
          // Both captions end at the same edge.
          expect(
            figures.right,
            tester.getRect(find.text('1,200 of 1,200 · 100%')).right,
          );
        } else {
          expect(figures.top, greaterThanOrEqualTo(name.bottom));
        }
      });
    }

    testWidgets('a cancelled note is grey', (tester) async {
      await _pump(tester, _bars(24, whole, [], docstatus: 2));
      expect(_fills(tester).single, [(AppColors.gray500, 100)]);
    });

    testWidgets('a tiny difference is not called 0', (tester) async {
      final row = [_row('a', 0.667)];
      expect(
        await texts(tester, _bars(0.67, row, [_slip('S1', 0, 1, 0.67)])),
        containsAll(['Short by 0.003', '0.003 over DN Qty']),
      );
    });

    testWidgets('straps without buckles', (tester) async {
      final straps = [_row('a', 24, 'Straps')];
      expect((await texts(tester, _bars(24, straps, []))).take(4), [
        'Delivery Note',
        '12 of 24 · 50%',
        'Check Buckles',
        'Straps without buckles count half.',
      ]);
      expect((await texts(tester, _bars(48, straps, []))).take(4), [
        'Delivery Note',
        '12 of 48 · 25%',
        'Short by 24',
        'Check Buckles',
      ]);
    });

    testWidgets('a tap opens the slips', (tester) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await _pump(
        tester,
        _bars(24, whole, [_slip('S1', 0, 1, 24)], onSlipsTap: () => taps++),
      );
      await tester.tap(find.text('Case #1'));
      expect(taps, 1);
      expect(
        find.bySemanticsLabel(RegExp('Case #1, Draft Packing Slip')),
        findsOneWidget,
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
      // Nothing to open.
      await _pump(tester, _bars(24, whole, [], onSlipsTap: () {}));
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });
  });
}
