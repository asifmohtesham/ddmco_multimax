import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/link_title_cache.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_fields.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/widgets/pos_dn_item_rate_filter_sheet.dart';

class _LinkApi extends ApiProvider {
  final searches = <(String, String, Map<String, dynamic>?)>[];
  bool fail = false;

  @override
  Future<List<LinkOption>> searchLinkOptionsWithTitle(
    String doctype, {
    required String titleField,
    String query = '',
    int limit = 20,
    Map<String, dynamic>? filters,
  }) async {
    expect(titleField, 'item_name');
    searches.add((doctype, query, filters));
    if (fail) throw Exception('offline');
    return const [
      LinkOption(name: 'TPL-A', title: 'TPL-A'),
      LinkOption(name: 'TPL-B', title: 'Leather Strap'),
    ];
  }
}

void main() {
  late _LinkApi api;

  Future<void> open(WidgetTester tester, {String? focusKey}) async {
    final c = Get.find<PosDnItemRateController>();
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () =>
                showPosDnItemRateFilterSheet(ctx, c, focusKey: focusKey),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => r'C:\temp\test_cookies',
    );
  });

  setUp(() {
    Get.testMode = true;
    api = _LinkApi();
    Get.put<ApiProvider>(api);
    Get.put(PosDnItemRateController());
  });
  tearDown(Get.reset);

  testWidgets('sheet shows all filter sections, defaults, and Run button',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () => showPosDnItemRateFilterSheet(ctx, c),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('POS Uploads'), findsOneWidget);
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Customer Groups'), findsOneWidget);
    expect(find.text('Item Groups'), findsOneWidget);
    expect(find.text('From Date'), findsOneWidget);
    expect(find.text('To Date'), findsOneWidget);
    expect(find.text('Show already-mapped'), findsOneWidget);
    expect(find.text('Only lines with a customer code'), findsOneWidget);
    expect(find.text('Run Report'), findsOneWidget);
    // From Date is pre-filled with the 30-day default from onInit.
    expect(c.fromDate.value, isNotNull);
    expect(find.text(c.fromDate.value!), findsOneWidget);
  });

  testWidgets('Variant Of searches template items only and adds the choice',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    await open(tester);
    expect(find.text('Variant Of'), findsOneWidget);
    final add = find.text('Add template item');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    // Focusing the search field may repeat the empty search.
    expect(api.searches, isNotEmpty);
    for (final (doctype, _, filters) in api.searches) {
      expect(doctype, 'Item');
      expect(filters, {'has_variants': 1});
    }

    // The name is a second line, only where it adds to the code.
    expect(find.text('TPL-A'), findsOneWidget);
    expect(find.text('Leather Strap'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'leather');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(api.searches.last.$2, 'leather');
    expect(api.searches.last.$3, {'has_variants': 1});

    // The code is stored, whichever line is tapped.
    await tester.tap(find.text('Leather Strap'));
    await tester.pumpAndSettle();
    expect(c.variantOfs, ['TPL-B']);
    expect(find.widgetWithText(InputChip, 'TPL-B'), findsOneWidget);
  });

  testWidgets('a failed template search ends in an empty list', (tester) async {
    api.fail = true;
    await open(tester, focusKey: 'variant_of');
    expect(find.text('No matches'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the Variant Of chip opens its picker', (tester) async {
    await open(tester, focusKey: 'variant_of');
    expect(find.text('Select Template Item'), findsOneWidget);
  });

  testWidgets('Variant Of follows the columns of the last result',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.columns = decodePosColumns(const [
      {'fieldname': 'status', 'label': 'Status'},
    ]);
    c.hasRun.value = true;
    await open(tester);
    expect(find.text('Variant Of'), findsNothing);
    expect(find.text('Item Groups'), findsOneWidget);

    // A result that arrives while the sheet is open updates it.
    c.columns = decodePosColumns(const [
      {'fieldname': 'variant_of', 'label': 'Variant Of'},
    ]);
    c.captions.value = const {'variant_of': 'Variant Of'};
    await tester.pump();
    expect(find.text('Variant Of'), findsOneWidget);
  });

  testWidgets('selected values render as removable chips', (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.posUploads.add('KA-2025-61960');
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () => showPosDnItemRateFilterSheet(ctx, c),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('KA-2025-61960'), findsOneWidget);
    // Material 3's InputChip defaults its delete icon to Icons.clear (see
    // flutter/material/input_chip.dart), not the pre-M3 Icons.cancel
    // fallback in chip.dart — this app runs Material 3.
    await tester.tap(find.descendant(
        of: find.widgetWithText(InputChip, 'KA-2025-61960'),
        matching: find.byIcon(Icons.clear)));
    await tester.pumpAndSettle();
    expect(c.posUploads, isEmpty);
  });
}
