import 'dart:async';

import 'package:dio/dio.dart' as dio;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/permission_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/global_widgets/doc_card_skeleton.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_logic.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_screen.dart';

Map<String, dynamic> _row(
  String id,
  String label,
  double amount, {
  String? parent,
  String type = 'manager',
  int? rank,
  String? note,
  double? previous,
  double? top10,
}) => {
  'node_id': id,
  'parent_id': parent,
  'row_type': type,
  'rank': rank,
  'label': label,
  'currency': 'AED',
  'total_amount': amount,
  'share': amount / 10,
  'upload_count': 4,
  'customer_count': parent == null ? 1 : null,
  'top_item': 'BELT $label',
  'top_item_amount': amount / 2,
  'top_item_by_qty': 'WALLET $label',
  'top_item_stock_qty': 1440,
  'note': note,
  'previous_amount': previous,
  'change_amount': previous == null ? null : amount - previous,
  'change_percent': previous == null || previous == 0
      ? null
      : (amount - previous) * 100 / previous,
  'is_new': previous == 0 ? 1 : 0,
  'top10_share': top10,
};

Map<String, dynamic> _stoppedRow(
  String id,
  String label,
  double amount, {
  String manager = 'Bea',
  String? note,
}) => {
  'node_id': 'stopped:$id',
  'parent_id': null,
  'indent': 0,
  'row_type': 'stopped',
  'label': label,
  'customer': id,
  'account_manager': manager == 'Not assigned' ? null : 'b@x.com',
  'account_manager_name': manager,
  'last_upload_date': '2026-08-31',
  'days_since': 108,
  'total_amount': amount,
  'upload_count': 2,
  'currency': 'AED',
  'note': note,
};

final _stoppedRows = [
  _stoppedRow('S1', 'Old Shop', 900),
  _stoppedRow(
    'S2',
    'Gone Store',
    250,
    manager: 'Not assigned',
    note: 'Linked Customer is not set',
  ),
];

const _stoppedSummary = [
  {'key': 'stopped_count', 'label': 'Stopped Buying', 'value': 2},
  {
    'key': 'stopped_since',
    'label': 'No POS Upload After',
    'value': '17 Sept 2026',
    'cutoff_date': '2026-09-17',
    'as_of_date': '2026-12-17',
    'months': 3,
  },
];

final _rows = [
  _row('m1', 'Bea', 600, rank: 1),
  _row('c1', 'Shop One', 600, parent: 'm1', type: 'customer'),
  _row('m2', 'Carl', 300, rank: 2),
  _row('c2', 'Shop Two', 300, parent: 'm2', type: 'customer'),
  _row('m0', 'Not assigned', 100, type: 'unassigned'),
  _row(
    'c0',
    'Shop Zero',
    100,
    parent: 'm0',
    type: 'customer',
    note: 'Linked Customer is not set',
  ),
];

class _Api extends ApiProvider {
  List<dynamic> rows = _rows;
  List<dynamic> stoppedRows = _stoppedRows;

  /// What the report sends back as `report_summary`; [stoppedSummary] in the
  /// "Stopped Buying" view.
  List<dynamic>? summary;
  List<dynamic>? stoppedSummary = _stoppedSummary;
  Object? failure;
  final requests = <Map<String, dynamic>?>[];
  final gates = <Completer<void>>[];
  bool gated = false;

  @override
  Future<dio.Response> getReport(
    String reportName, {
    Map<String, dynamic>? filters,
  }) async {
    expect(reportName, 'POS Upload by Account Manager');
    requests.add(filters);
    final stopped = filters?['view'] == 'Stopped Buying';
    final result = stopped ? stoppedRows : rows;
    final reportSummary = stopped ? stoppedSummary : summary;
    if (gated) {
      final gate = Completer<void>();
      gates.add(gate);
      await gate.future;
    }
    if (failure case final error?) throw error;
    return dio.Response(
      requestOptions: dio.RequestOptions(path: '/'),
      statusCode: 200,
      data: {
        'message': {
          'result': result,
          'columns': null,
          'report_summary': reportSummary,
        },
      },
    );
  }
}

void main() {
  late _Api api;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => r'C:\temp\test_cookies',
        );
  });

  setUp(() {
    Get.testMode = true;
    api = _Api();
    Get.put<ApiProvider>(api);
    Get.put(PermissionService());
    Get.put(AuthenticationController());
  });
  tearDown(Get.reset);

  Future<PosUploadDashboardController> pump(
    WidgetTester tester, {
    ThemeData? theme,
    Size size = const Size(390, 2400),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = Get.put(
      PosUploadDashboardController(now: () => DateTime(2026, 12, 17)),
    );
    await tester.pumpWidget(
      GetMaterialApp(theme: theme, home: const PosUploadDashboardScreen()),
    );
    settle ? await tester.pumpAndSettle() : await tester.pump();
    return controller;
  }

  testWidgets('opens on this year, ranked, with both top items and totals', (
    tester,
  ) async {
    await pump(tester);

    expect(api.requests, [
      {
        'from_date': '2026-01-01',
        'to_date': '2026-12-17',
        'compare_by': 'Year',
      },
    ]);
    expect(find.text('AED 1,000.00'), findsOneWidget);
    expect(find.textContaining('Highest: Bea'), findsOneWidget);
    expect(find.text('AED 600.00'), findsOneWidget);
    expect(find.textContaining('BELT Bea'), findsOneWidget);
    expect(find.textContaining('WALLET Bea  1,440 pcs'), findsOneWidget);
    expect(find.text('10.0% of sales has no account manager.'), findsOneWidget);
    expect(
      find.text('End of list\n12 POS Uploads · AED 1,000.00'),
      findsOneWidget,
    );
    expect(find.text('Shop One'), findsNothing);
  });

  testWidgets('a tap opens and closes a manager\'s customers', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Not assigned'));
    await tester.pumpAndSettle();
    expect(find.text('Shop Zero'), findsOneWidget);
    expect(find.text('Linked Customer is not set'), findsOneWidget);
    expect(find.text('Shop One'), findsNothing);
    await tester.tap(find.text('Not assigned'));
    await tester.pumpAndSettle();
    expect(find.text('Shop Zero'), findsNothing);
  });

  testWidgets('search opens the matches and shows no misleading totals', (
    tester,
  ) async {
    final controller = await pump(tester);
    controller.searchQuery.value = 'shop two';
    await tester.pumpAndSettle();
    expect(find.text('Shop Two'), findsOneWidget);
    expect(find.text('Bea'), findsNothing);
    expect(find.text('Total Amount'), findsNothing);
    expect(find.text('End of list'), findsOneWidget);
  });

  testWidgets('a period tapped during a run wins over the older answer', (
    tester,
  ) async {
    api.gated = true;
    final controller = await pump(tester, settle: false);
    await tester.pump();
    expect(find.byType(DocCardSkeletonList), findsOneWidget);

    api.rows = [_row('m9', 'Dana', 50, rank: 1)];
    await tester.tap(find.text('Last month'));
    await tester.pump();
    expect(api.requests.last, {
      'from_date': '2026-11-01',
      'to_date': '2026-11-30',
      'compare_by': 'Month',
    });
    api.gates[1].complete();
    await tester.pump();
    api.gates[0].complete();
    await tester.pumpAndSettle();
    expect(controller.managers.single.label, 'Dana');
    expect(controller.isRunning.value, isFalse);
  });

  testWidgets('filters reach the report; own dates leave the period chips', (
    tester,
  ) async {
    final controller = await pump(tester);
    controller.filterControllers['from_date']!.text = '2026-03-05';
    controller.filterControllers['account_manager']!.text = 'a@x.com\nb@x.com';
    controller.filterControllers['status']!.text = 'Completed';
    await controller.runReport();
    expect(api.requests.last, {
      'from_date': '2026-03-05',
      'to_date': '2026-12-17',
      'account_manager': ['a@x.com', 'b@x.com'],
      'status': ['Completed'],
    });
    expect(controller.period.value, isNull);
    expect(controller.activeFilters.keys, [
      'from_date',
      'to_date',
      'account_manager',
      'status',
    ]);

    await controller.clearFilter('from_date');
    expect(controller.period.value, SalesPeriod.thisYear);
    expect(controller.activeFilters.keys, ['account_manager', 'status']);

    controller.filterControllers['from_date']!.text = '2027-01-01';
    expect(controller.validateFilters(), 'From Date is after To Date.');
    await tester.pumpAndSettle();
  });

  testWidgets('a refused report explains itself and can be retried', (
    tester,
  ) async {
    final request = dio.RequestOptions(path: '/');
    api.failure = dio.DioException(
      requestOptions: request,
      response: dio.Response(requestOptions: request, statusCode: 403),
    );
    await pump(tester);
    expect(find.textContaining("don't have permission"), findsOneWidget);
    api.failure = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Bea'), findsOneWidget);
  });

  testWidgets('an empty period says so', (tester) async {
    api.rows = [];
    await pump(tester, size: const Size(390, 900));
    expect(find.text('No POS Uploads'), findsOneWidget);
  });

  testWidgets('a hidden field leaves every card', (tester) async {
    final controller = await pump(tester);
    await controller.fields.setVisible('top_item_by_qty', false);
    await tester.pumpAndSettle();
    expect(find.textContaining('WALLET Bea'), findsNothing);
    expect(find.textContaining('BELT Bea'), findsOneWidget);
  });

  testWidgets('compares with the period before, like with like', (
    tester,
  ) async {
    api.rows = [
      _row('m1', 'Bea', 600, rank: 1, previous: 500, top10: 76),
      _row('c1', 'Shop One', 600, parent: 'm1', type: 'customer', previous: 0),
      _row('m2', 'Carl', 300, rank: 2, previous: 400),
    ];
    api.summary = [
      {
        'key': 'previous_period',
        'label': 'Previous',
        'value': 900,
        'from_date': '2025-01-01',
        'to_date': '2025-12-17',
        'change_amount': 0,
        'change_percent': 0,
      },
      {
        'key': 'top10_share',
        'label': 'Top 10 of 343 Customers',
        'value': 45.24,
        'customer_count': 343,
      },
    ];
    await pump(tester);

    expect(
      find.textContaining('0.0% from AED 900.00 (1 Jan 2025 – 17 Dec 2025)'),
      findsOneWidget,
    );
    expect(
      find.text('Top 10 of 343 customers: 45.2% of sales'),
      findsOneWidget,
    );
    expect(find.textContaining('+20.0%  from AED 500.00'), findsOneWidget);
    expect(find.textContaining('\u221225.0%  from AED 400.00'), findsOneWidget);
    // One customer only: its top 10 share would be 100%, so it is not shown.
    expect(find.textContaining('Top 10 customers'), findsNothing);

    await tester.tap(find.text('Bea'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('New  nothing in the period before'),
      findsOneWidget,
    );
  });

  testWidgets('a manager with more than 10 customers shows their share', (
    tester,
  ) async {
    api.rows = [
      {..._row('m1', 'Bea', 600, rank: 1, top10: 76.4), 'customer_count': 11},
    ];
    final controller = await pump(tester);
    expect(find.textContaining('Top 10 customers: 76%'), findsOneWidget);
    await controller.fields.setVisible('top10_share', false);
    await tester.pumpAndSettle();
    expect(find.textContaining('Top 10 customers'), findsNothing);
  });

  testWidgets('targets show per manager and in the summary', (tester) async {
    api.rows = [
      {
        ..._row('m1', 'Bea', 600, rank: 1),
        'target_amount': 800,
        'target_achieved': 75,
      },
      // A target and no sales yet.
      {
        ..._row('m3', 'Dana', 0, rank: 3),
        'customer_count': 0,
        'target_amount': 500,
        'target_achieved': 0,
      },
      _row('m2', 'Carl', 300, rank: 2),
    ];
    api.summary = [
      {
        'key': 'target',
        'value': 1300,
        'achieved_amount': 600,
        'achieved_percent': 46.2,
        'manager_count': 2,
      },
    ];
    final controller = await pump(tester);
    expect(find.text('Target AED 800.00 · 75.0% reached'), findsOneWidget);
    expect(find.text('Target AED 500.00 · 0.0% reached'), findsOneWidget);
    expect(
      find.text('Target AED 1,300.00 · 46.2% reached (2 account managers)'),
      findsOneWidget,
    );
    expect(find.textContaining('Target AED 300'), findsNothing);

    await controller.fields.setVisible('target', false);
    await tester.pumpAndSettle();
    expect(find.textContaining('reached'), findsNWidgets(1));
  });

  testWidgets('no earlier data is said, not shown as growth', (tester) async {
    api.rows = [_row('m1', 'Bea', 600, rank: 1)];
    api.summary = [
      {
        'key': 'previous_period',
        'label': 'Comparison',
        'value': 'No comparison: POS Upload data starts on 19 Jun 2025.',
        'from_date': null,
        'to_date': null,
      },
    ];
    await pump(tester);
    expect(
      find.text('No comparison: POS Upload data starts on 19 Jun 2025.'),
      findsOneWidget,
    );
    expect(find.textContaining('New'), findsNothing);
    expect(find.textContaining('from AED'), findsNothing);
  });

  testWidgets('stopped buying: largest first, searchable, with totals', (
    tester,
  ) async {
    final controller = await pump(tester);
    await tester.tap(find.text('Stopped buying'));
    await tester.pumpAndSettle();

    expect(api.requests.last, {'view': 'Stopped Buying'});
    expect(find.text('This month'), findsNothing);
    expect(find.text('2 customers'), findsOneWidget);
    expect(
      find.text(
        'AED 1,150.00 bought before · no POS Upload after 17 Sep 2026 '
        '(3 months)',
      ),
      findsOneWidget,
    );
    expect(find.text('Old Shop'), findsOneWidget);
    expect(
      find.text('Last POS Upload 31 Aug 2026 · 108 days ago'),
      findsNWidgets(2),
    );
    expect(find.text('Linked Customer is not set'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Old Shop')).dy,
      lessThan(tester.getTopLeft(find.text('Gone Store')).dy),
    );
    expect(
      find.text('End of list\n2 customers · AED 1,150.00'),
      findsOneWidget,
    );

    controller.searchQuery.value = 'not assigned';
    await tester.pumpAndSettle();
    expect(find.text('Old Shop'), findsNothing);
    expect(find.text('End of list\n1 customer · AED 250.00'), findsOneWidget);

    controller.searchQuery.value = '';
    await tester.tap(find.text('Account managers'));
    await tester.pumpAndSettle();
    expect(api.requests.last, {
      'from_date': '2026-01-01',
      'to_date': '2026-12-17',
      'compare_by': 'Year',
    });
    expect(find.text('Bea'), findsOneWidget);
  });

  testWidgets('stopped buying from an older report asks for an update', (
    tester,
  ) async {
    final controller = await pump(tester);
    api.stoppedSummary = null;
    api.stoppedRows = _rows;
    await controller.selectView(DashboardView.stopped);
    await tester.pumpAndSettle();
    expect(find.textContaining('older than this app'), findsOneWidget);
    expect(find.text('Bea'), findsNothing);
  });

  testWidgets('nobody stopped buying says so', (tester) async {
    api.stoppedRows = [];
    final controller = await pump(tester, size: const Size(390, 900));
    await controller.selectView(DashboardView.stopped);
    await tester.pumpAndSettle();
    expect(find.text('No one stopped buying'), findsOneWidget);
  });

  testWidgets('fits a narrow dark screen with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, theme: ThemeData.dark(), size: const Size(320, 3600));
    await tester.tap(find.text('Bea'));
    await tester.pumpAndSettle();
    expect(find.text('Shop One'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stopped buying fits a narrow dark screen with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = await pump(
      tester,
      theme: ThemeData.dark(),
      size: const Size(320, 3600),
    );
    await controller.selectView(DashboardView.stopped);
    await tester.pumpAndSettle();
    expect(find.text('Old Shop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
