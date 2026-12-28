import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/main.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/shared/pos_upload/packing_widgets.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

/// 480 of 1,560 with 120 in draft, on three cases of which one is shared.
PackingOverview _overview(PackingStatus status) {
  final (packed, draft) = switch (status) {
    PackingStatus.notPacked => (0.0, 0.0),
    PackingStatus.packing => (480.0, 120.0),
    PackingStatus.partPacked => (480.0, 0.0),
    PackingStatus.packed => (1560.0, 0.0),
    PackingStatus.over => (1600.0, 0.0),
  };
  PackingSlipRow slip(String name, int docstatus, int to, double qty) =>
      PackingSlipRow.fromJson({
        'name': name,
        'docstatus': docstatus,
        'from_case_no': 2,
        'to_case_no': to,
        'dn_detail': 'row',
        'qty': qty,
      });
  final overview = PackingOverview.compute(
    posItems: [
      PosUploadItem.fromJson({'idx': 1, 'stock_qty': 1560, 'stock_uom': 'Nos'}),
    ],
    noteItems: [
      DeliveryNoteItem.fromJson({
        'name': 'row',
        'item_code': 'A',
        'custom_invoice_serial_number': '1',
        'qty': 1560,
        'uom': 'Nos',
        'stock_uom': 'Nos',
        'stock_qty': 1560,
      }),
    ],
    slips: [slip('S1', 1, 4, packed), slip('S2', 0, 2, draft)],
    noteDocstatus: 0,
  );
  expect(overview.status, status);
  return overview;
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  double width = 360,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark
          ? buildAppTheme(AppScheme.dark, Brightness.dark)
          : buildAppTheme(AppScheme.light, Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 900),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final brightness in Brightness.values) {
    group(brightness.name, () {
      for (final status in PackingStatus.values) {
        testWidgets('${status.name} is readable', (tester) async {
          await _pump(
            tester,
            PackingSummaryBanner(packing: _overview(status)),
            brightness: brightness,
          );
          final context = tester.element(find.byType(PackingSummaryBanner));
          final surface = Theme.of(context).colorScheme.surface;
          final pill = find.byType(StatusPill);
          // The pill is checked in its own test; here, what sits on the card.
          for (final element in find.byType(Text).evaluate()) {
            if (find
                .descendant(of: pill, matching: find.byWidget(element.widget))
                .evaluate()
                .isNotEmpty) {
              continue;
            }
            final text = element.widget as Text;
            final spans = <InlineSpan>[
              if (text.textSpan case final span?) ...[
                span,
                ...?(span as TextSpan).children,
              ],
            ];
            for (final ink in [
              text.style?.color,
              for (final span in spans) span.style?.color,
            ].nonNulls) {
              expect(
                _contrast(ink, surface),
                greaterThanOrEqualTo(4.5),
                reason: '"${text.data ?? text.textSpan!.toPlainText()}"',
              );
            }
          }
          expect(
            [
              for (final pill in tester.widgetList<StatusPill>(pill))
                (pill.status, pill.colorStatus),
            ],
            switch (status) {
              PackingStatus.notPacked => [
                ('0 of 1,560 packed', 'Submitted'),
                ('1,560 not started', 'Disabled'),
              ],
              PackingStatus.packing => [
                ('120 in draft', 'Draft'),
                ('480 of 1,560 packed', 'Submitted'),
                ('960 not started', 'Disabled'),
              ],
              PackingStatus.partPacked => [
                ('480 of 1,560 packed', 'Submitted'),
                ('1,080 not started', 'Disabled'),
              ],
              PackingStatus.packed => [('1,560 of 1,560 packed', 'Submitted')],
              PackingStatus.over => [
                ('Over DN Qty', 'Draft'),
                ('1,600 of 1,560 packed', 'Submitted'),
              ],
            },
          );
        });
      }

      testWidgets('fits a narrow screen with large text', (tester) async {
        await _pump(
          tester,
          Column(
            children: [
              PackingSummaryBanner(
                packing: _overview(PackingStatus.packing),
                failed: true,
              ),
            ],
          ),
          brightness: brightness,
          width: 320,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('the banner says what the figures need', (tester) async {
    await _pump(
      tester,
      PackingSummaryBanner(packing: _overview(PackingStatus.packing)),
    );
    for (final text in [
      '120 in draft',
      '480 of 1,560 packed',
      '960 not started',
      '3 Cases',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('On more than one Packing Slip: case 2.'), findsOneWidget);

    await _pump(tester, const PackingSummaryBanner(packing: null));
    expect(find.text('Loading Packing Slips…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  /// The Packing card of a note of whole rows, each `(line, DN Qty, slip qty)`.
  Future<void> pumpCard(
    WidgetTester tester,
    List<(int, double, double)> rows,
  ) => _pump(
    tester,
    PackingSummaryBanner(
      packing: PackingOverview.compute(
        posItems: [
          for (final (line, dnQty, _) in rows)
            PosUploadItem.fromJson({
              'idx': line,
              'stock_qty': dnQty,
              'stock_uom': 'Nos',
            }),
        ],
        noteItems: [
          for (final (line, dnQty, _) in rows)
            DeliveryNoteItem.fromJson({
              'name': 'row-$line',
              'item_code': 'A',
              'custom_invoice_serial_number': '$line',
              'qty': dnQty,
              'uom': 'Nos',
              'stock_uom': 'Nos',
              'stock_qty': dnQty,
              'conversion_factor': 1,
            }),
        ],
        slips: [
          for (final (line, _, slipQty) in rows)
            if (slipQty > 0)
              PackingSlipRow.fromJson({
                'name': 'S$line',
                'docstatus': 1,
                'from_case_no': line,
                'to_case_no': line,
                'dn_detail': 'row-$line',
                'qty': slipQty,
              }),
        ],
        noteDocstatus: 0,
      ),
    ),
  );

  testWidgets('a line over its DN Qty leaves the short one in the bar', (
    tester,
  ) async {
    await pumpCard(tester, [(1, 24, 36), (2, 24, 0)]);
    expect(find.text('Over DN Qty'), findsOneWidget);
    expect(find.text('36 of 48 packed'), findsOneWidget);
    expect(find.text('24 not started'), findsOneWidget);
    expect(
      [
        for (final part in tester.widgetList<Expanded>(
          find.ancestor(
            of: find.byType(ColoredBox),
            matching: find.descendant(
              of: find.byType(ClipRRect),
              matching: find.byType(Expanded),
            ),
          ),
        ))
          part.flex,
      ],
      [600, 400],
    );
  });

  testWidgets('no pill for a remainder that would read 0', (tester) async {
    await pumpCard(tester, [(1, 1, 0.996)]);
    expect(find.text('1 of 1 packed'), findsOneWidget);
    expect(find.textContaining('not started'), findsNothing);
  });
}
