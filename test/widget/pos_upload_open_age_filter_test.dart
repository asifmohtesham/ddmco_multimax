import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/customer_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/modules/global_widgets/filter_chip_widget.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_open_age.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_screen.dart';
import 'package:multimax/app/modules/pos_upload/widgets/pos_upload_open_age_bar.dart';
import 'package:multimax/main.dart' show buildAppTheme;

Response _ok(List<Map<String, dynamic>> rows) => Response(
  requestOptions: RequestOptions(path: ''),
  statusCode: 200,
  data: {'data': rows},
);

/// 25 open uploads, so the first page (20) is not all of them.
final _rows = [
  for (var i = 0; i < 25; i++)
    {
      'name': 'PU-${(i + 1).toString().padLeft(4, '0')}',
      'customer': 'CUST-${i % 3}',
      'date': '2026-10-${(i + 1).toString().padLeft(2, '0')}',
      'modified': '2026-10-${(i + 1).toString().padLeft(2, '0')} 10:00:00',
      'status': i.isEven ? 'Pending' : 'In Progress',
      'total_amount': 100.0 * (i + 1),
    },
];

class _FakePosUploadProvider extends PosUploadProvider {
  final listCalls = <(Map<String, dynamic>, String, int)>[];
  final totalsCalls = <Map<String, dynamic>>[];
  bool failTotals = false;

  @override
  Future<Response> getPosUploads({
    int limit = 50,
    int limitStart = 0,
    Map<String, dynamic>? filters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) async {
    listCalls.add((Map.of(filters ?? {}), orderBy, limitStart));
    return _ok(_rows.skip(limitStart).take(limit).toList());
  }

  @override
  Future<Response> getAmountRows(Map<String, dynamic> filters) async {
    totalsCalls.add(Map.of(filters));
    if (failTotals) throw Exception('offline');
    return _ok([
      for (final row in _rows) {'total_amount': row['total_amount']},
    ]);
  }
}

class _FakeCustomerProvider extends CustomerProvider {
  @override
  Future<Response> getCustomers({int limit = 0, String? searchTerm}) async =>
      _ok(const []);
}

void main() {
  late _FakePosUploadProvider provider;
  late PosUploadController controller;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall call) async => r'C:\temp\test_cookies',
        );
  });

  setUp(() {
    Get.testMode = true;
    Get.put(ApiProvider());
    provider = _FakePosUploadProvider();
    Get.put<PosUploadProvider>(provider);
    Get.put<CustomerProvider>(_FakeCustomerProvider());
    controller = Get.put(PosUploadController())
      ..today = () => DateTime(2026, 12, 17);
  });
  tearDown(Get.reset);

  Future<void> pumpList(WidgetTester tester, {bool dark = false}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = dark
        ? buildAppTheme(AppScheme.dark, Brightness.dark)
        : buildAppTheme(AppScheme.light, Brightness.light);
    await tester.pumpWidget(GetMaterialApp(
      theme: theme,
      darkTheme: theme,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const PosUploadScreen(),
    ));
    await tester.pumpAndSettle();
  }

  final chip = find.byKey(const ValueKey('open-age-chip'));

  testWidgets('chip filters open uploads older than 30 days, oldest first',
      (tester) async {
    await pumpList(tester);
    expect(find.byType(PosUploadOpenAgeBar), findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();

    final (filters, orderBy, start) = provider.listCalls.last;
    expect(start, 0);
    expect(orderBy, 'date asc');
    expect(filters['open_age_status'], [
      'POS Upload',
      'status',
      'not in',
      ['Delivered', 'Completed', 'Cancelled'],
    ]);
    expect(filters['open_age_date'], ['POS Upload', 'date', '<', '2026-11-17']);
    expect(filters.containsKey(PosUploadOpenAge.filterKey), isFalse);
    expect(provider.totalsCalls.single, filters);
  });

  testWidgets('bar shows the count and total of every match, not the page',
      (tester) async {
    await pumpList(tester);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    // 20 rows loaded, 25 match: 100 + 200 + … + 2,500 = 32,500.
    expect(controller.posUploads.length, 20);
    expect(find.text('25 uploads open longer than 30 days'), findsOneWidget);
    expect(find.text('32,500.00'), findsOneWidget);
    // Cards show age and amount instead of the last change.
    expect(find.text('77 days · 100.00'), findsOneWidget);

    // Loading the next page keeps the totals.
    controller.fetchPosUploads(isLoadMore: true);
    await tester.pumpAndSettle();
    expect(controller.posUploads.length, 25);
    expect(provider.totalsCalls, hasLength(1));
    expect(find.text('32,500.00'), findsOneWidget);
  });

  testWidgets('a failed total shows no figure', (tester) async {
    provider.failTotals = true;
    await pumpList(tester);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('Total not available. Pull to refresh.'), findsOneWidget);
    expect(find.byKey(const ValueKey('open-age-amount')), findsNothing);
  });

  testWidgets('header chip changes the days; turning off restores the sort',
      (tester) async {
    await pumpList(tester);
    controller.setSort('customer', 'asc');
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(controller.sortField.value, 'date');

    await tester.tap(find.widgetWithText(FilterChipWidget, 'Open > 30 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('60 days'));
    await tester.pumpAndSettle();
    expect(controller.openAgeDays, 60);
    expect(provider.listCalls.last.$1['open_age_date'][3], '2026-10-18');
    expect(find.text('25 uploads open longer than 60 days'), findsOneWidget);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(controller.openAgeDays, isNull);
    expect(provider.listCalls.last.$1.containsKey('open_age_date'), isFalse);
    expect(provider.listCalls.last.$2, 'customer asc');
    expect(find.byType(PosUploadOpenAgeBar), findsNothing);
  });

  testWidgets('combines with the status filter and survives the filter sheet',
      (tester) async {
    await pumpList(tester);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    controller.toggleStatusFilter('Pending');
    await tester.pumpAndSettle();
    var filters = provider.listCalls.last.$1;
    expect(filters['status'], [
      'in',
      ['Pending', ''],
    ]);
    expect(filters['open_age_status'], isNotNull);

    controller.applyFilters({'customer': 'CUST-1'});
    await tester.pumpAndSettle();
    filters = provider.listCalls.last.$1;
    expect(filters['customer'], 'CUST-1');
    expect(filters['open_age_date'], isNotNull);
    expect(controller.openAgeDays, 30);

    controller.clearFilters();
    await tester.pumpAndSettle();
    expect(controller.openAgeDays, isNull);
    expect(controller.sortField.value, 'modified');
  });

  for (final dark in [false, true]) {
    testWidgets('bar text uses theme inks (${dark ? 'dark' : 'light'})',
        (tester) async {
      await pumpList(tester, dark: dark);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(PosUploadOpenAgeBar));
      final count = tester.widget<Text>(
        find.byKey(const ValueKey('open-age-count')),
      );
      expect(count.style?.color, context.scheme.text);
      final icon = tester.widget<Icon>(find.descendant(
        of: find.byType(PosUploadOpenAgeBar),
        matching: find.byIcon(Icons.hourglass_bottom),
      ));
      expect(icon.color, dark ? AppColors.orange300 : AppColors.orange700);
    });
  }
}
