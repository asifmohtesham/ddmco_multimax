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
};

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
    note: 'No matching Customer',
  ),
];

class _Api extends ApiProvider {
  List<dynamic> rows = _rows;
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
    final result = rows;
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
        'message': {'result': result, 'columns': null},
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
      {'from_date': '2026-01-01', 'to_date': '2026-12-17'},
    ]);
    expect(find.text('AED 1,000.00'), findsOneWidget);
    expect(find.textContaining('Highest: Bea'), findsOneWidget);
    expect(find.text('AED 600.00'), findsOneWidget);
    expect(find.textContaining('BELT Bea'), findsOneWidget);
    expect(find.textContaining('WALLET Bea  1,440 pcs'), findsOneWidget);
    expect(
      find.text('10.0% of sales has no account manager.'),
      findsOneWidget,
    );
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
    expect(find.text('No matching Customer'), findsOneWidget);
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

  testWidgets('fits a narrow dark screen with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(
      tester,
      theme: ThemeData.dark(),
      size: const Size(320, 3600),
    );
    await tester.tap(find.text('Bea'));
    await tester.pumpAndSettle();
    expect(find.text('Shop One'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
