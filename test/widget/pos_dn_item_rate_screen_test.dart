import 'dart:async';

import 'package:dio/dio.dart' as dio;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/permission_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/global_widgets/count_badge.dart';
import 'package:multimax/app/modules/global_widgets/doc_card_skeleton.dart';
import 'package:multimax/app/modules/global_widgets/filter_chip_widget.dart';
import 'package:multimax/app/modules/global_widgets/result_count_pill.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_grouping.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_screen.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/widgets/pos_dn_group_header.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/widgets/pos_dn_item_rate_tile.dart';

class _LegacyReportApi extends ApiProvider {
  Completer<dio.Response>? responseGate;

  @override
  Future<dio.Response> runPosDnItemRateReport({
    List<String> posUploads = const [],
    String? fromDate,
    String? toDate,
    List<String> customers = const [],
    List<String> customerGroups = const [],
    List<String> itemGroups = const [],
    List<String> variantOfs = const [],
    bool showMapped = false,
    bool onlyCoded = false,
  }) async => await responseGate?.future ?? dio.Response(
    requestOptions: dio.RequestOptions(path: '/api/method/report'),
    statusCode: 200,
    data: const {
      'message': {
        'columns': [
          'Status',
          {'fieldname': 'other_qty', 'label': 'POS Qty'},
          null,
          'Customer Code:Data:90',
          'POS QTY:Float:60',
          'DN Qty',
          'POS #',
          'Invoice Serial Number',
        ],
        'result': [
          ['No delivery line', 99, '', 'C-17', 6, null, 'POS-42', 3],
        ],
      },
    },
  );
}

void main() {
  late _LegacyReportApi api;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => r'C:\temp\test_cookies',
    );
  });

  setUp(() {
    Get.testMode = true;
    api = _LegacyReportApi();
    Get.put<ApiProvider>(api);
    Get.put(PermissionService());
    Get.put(AuthenticationController());
    Get.put(PosDnItemRateController());
  });
  tearDown(Get.reset);

  List<Map<String, dynamic>> fourRows() => [
        {'status': 'New', 'ref_code': '5067101', 'item_code': '2001272',
         'upload_item': 'STRAP TX', 'pos_upload': 'KA-1', 'idx': 1},
        {'status': 'Already mapped', 'ref_code': '5067102',
         'item_code': '2001273', 'upload_item': 'BELT PU',
         'pos_upload': 'KA-1', 'idx': 2},
        {'status': 'No delivery line', 'ref_code': '5067103',
         'upload_item': 'WALLETS COW', 'pos_upload': 'KA-1', 'idx': 3},
        {'status': 'No code', 'upload_item': 'CARD CASE',
         'pos_upload': 'KA-1', 'idx': 4},
      ];

  testWidgets('shows the run prompt before any run', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();
    expect(find.textContaining('Run Report'), findsWidgets);
  });

  testWidgets('legacy POS columns preserve the identities, Fields and totals',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = Get.find<PosDnItemRateController>();
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await controller.runReport();
    await tester.pumpAndSettle();

    final parsed = controller.reportRows.single;
    expect(parsed['other_qty'], 99);
    expect(parsed['upload_qty'], 6);
    expect(controller.fields.state.value.label('upload_qty'), 'POS QTY');
    expect(find.text('No delivery line'), findsWidgets);
    expect(find.text('C-17'), findsOneWidget);
    expect(find.text('POS-42 · Invoice Serial Number 3'), findsOneWidget);
    expect(find.text('End of list · 1 row'), findsOneWidget);
    expect(find.text('6'), findsNWidgets(2));
  });

  testWidgets('renders summary counts and one tile per row', (tester) async {
    // The default 800x600 test surface only leaves room for ~1 of the 4
    // tiles below the DocTypeListHeader + summary strip + chip row (lazy
    // slivers only build on-screen children) — enlarge so all 4 render.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll(fourRows());
    c.hasRun.value = true;
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();

    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('1 no delivery'), findsOneWidget);
    expect(find.text('1 no code'), findsOneWidget);
    expect(find.text('STRAP TX'), findsOneWidget);
    expect(find.text('CARD CASE'), findsOneWidget);
  });

  testWidgets('status chip filters the list', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll(fourRows());
    c.hasRun.value = true;
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();

    // The chip label is 'No delivery line (1)' — textContaining hits the chip
    // (chips row precedes the tile list in the tree, so .first is the chip).
    await tester.tap(find.textContaining('No delivery line').first);
    await tester.pump();
    expect(find.text('WALLETS COW'), findsOneWidget);
    expect(find.text('STRAP TX'), findsNothing);
  });

  testWidgets('Already mapped chip appears only when such rows exist',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll(
        fourRows().where((r) => r['status'] != 'Already mapped').toList());
    c.hasRun.value = true;
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();
    expect(find.text('Already mapped'), findsNothing);
  });

  testWidgets('error state renders when a run failed with no rows',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.errorMessage.value = 'Report not deployed on this instance.';
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();
    expect(find.text('Report not deployed on this instance.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a pending toolbar run repaints the skeleton as Retry', (
    tester,
  ) async {
    api.responseGate = Completer<dio.Response>();
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Run report').hitTestable());
    await tester.pump();
    expect(find.byType(DocCardSkeletonList), findsOneWidget);

    api.responseGate!.completeError(StateError('report unavailable'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(DocCardSkeletonList), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    expect(Get.find<PosDnItemRateController>().isRunning.value, isFalse);
  });

  testWidgets('removing a Customer Group chip updates the live filter badge', (
    tester,
  ) async {
    final controller = Get.find<PosDnItemRateController>();
    controller.customerGroups.add('Retail');
    await controller.runReport();
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pumpAndSettle();
    final revision = controller.resultRevision.value;

    void expectBadge(int count) {
      final filter = find.byTooltip('Filters, $count active').hitTestable();
      expect(filter, findsOneWidget);
      final badge = find.descendant(
        of: filter,
        matching: find.byType(CountBadge),
      );
      expect(tester.widget<CountBadge>(badge).count, count);
    }

    expectBadge(2);
    final groupChip = find.widgetWithText(FilterChipWidget, 'Groups: 1');
    await tester.tap(
      find.descendant(of: groupChip, matching: find.byIcon(Icons.close)),
    );
    await tester.pumpAndSettle();
    expectBadge(1);
    expect(groupChip, findsNothing);
    expect(controller.customerGroups, isEmpty);
    expect(controller.resultRevision.value, revision);
  });

  testWidgets('shows an end-of-list footer with summed quantities',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll([
      {'status': 'New', 'ref_code': '1', 'item_code': 'A',
       'upload_item': 'X', 'upload_qty': 84, 'dn_qty': 12, 'pos_upload': 'K', 'idx': 1},
      {'status': 'New', 'ref_code': '2', 'item_code': 'B',
       'upload_item': 'Y', 'upload_qty': 12, 'dn_qty': 12, 'pos_upload': 'K', 'idx': 2},
    ]);
    c.hasRun.value = true;
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();

    expect(find.textContaining('End of list'), findsOneWidget);
    // POS Qty total 96, DN Qty total 24 appear in the footer.
    expect(find.textContaining('96'), findsWidgets);
    expect(find.textContaining('24'), findsWidgets);
  });

  testWidgets('wraps the scroll view in a Scrollbar', (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll(fourRows());
    c.hasRun.value = true;
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();
    expect(find.byType(Scrollbar), findsOneWidget);
  });

  testWidgets('shows a ResultCountPill with the filtered row count',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll(fourRows()); // 4 rows
    c.hasRun.value = true;
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();
    expect(find.byType(ResultCountPill), findsOneWidget);
    expect(find.textContaining('4'), findsWidgets);
  });

  testWidgets(
      'grouped branch renders group headers and collapses on tap',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final c = Get.find<PosDnItemRateController>();
    c.reportRows.assignAll([
      {'status': 'New', 'ref_code': '1', 'item_code': 'A',
       'item_group': 'Bags', 'upload_item': 'BAG A', 'pos_upload': 'K',
       'idx': 1},
      {'status': 'New', 'ref_code': '2', 'item_code': 'B',
       'item_group': 'Bags', 'upload_item': 'BAG B', 'pos_upload': 'K',
       'idx': 2},
      {'status': 'New', 'ref_code': '3', 'item_code': 'C',
       'item_group': 'Straps', 'upload_item': 'STRAP C', 'pos_upload': 'K',
       'idx': 3},
    ]);
    c.hasRun.value = true;
    c.setPrimaryGroup(PosDnGroupField.itemGroup);
    await tester.pumpWidget(const GetMaterialApp(home: PosDnItemRateScreen()));
    await tester.pump();

    // Two item-group headers (Bags, Straps), one per group. Tile rows also
    // render their item_group as a label, so scope the header-title lookup
    // to descendants of PosDnGroupHeader to avoid over-matching those.
    expect(find.byType(PosDnGroupHeader), findsNWidgets(2));
    expect(
        find.descendant(
            of: find.byType(PosDnGroupHeader), matching: find.text('Bags')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(PosDnGroupHeader),
            matching: find.text('Straps')),
        findsOneWidget);
    expect(find.byType(PosDnItemRateTile), findsNWidgets(3));

    // Collapse the "Bags" group (sorted first, alphabetically) — its two
    // rows should disappear while the "Straps" row (and both headers) stay.
    await tester.tap(find.byType(PosDnGroupHeader).first);
    await tester.pump();

    expect(find.byType(PosDnGroupHeader), findsNWidgets(2));
    expect(find.byType(PosDnItemRateTile), findsNWidgets(1));
    expect(find.text('BAG A'), findsNothing);
    expect(find.text('BAG B'), findsNothing);
    expect(find.text('STRAP C'), findsOneWidget);
  });
}
