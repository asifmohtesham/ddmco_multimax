import 'dart:async';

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

  /// Plain link searches (Customer, Customer Group, Item Group): doctype,
  /// query, filters.
  final linkSearches = <(String, String, Map<String, dynamic>?)>[];

  /// Group → parent group, for the tree reads; null makes them fail.
  Map<String, String?>? customerGroupTree = const {
    'All Customer Groups': null,
    'Retail': 'All Customer Groups',
    'Boutique': 'Retail',
    'Wholesale': 'All Customer Groups',
    'Export': 'All Customer Groups',
  };
  Map<String, String?>? itemGroupTree = const {
    'All Item Groups': null,
    'Products': 'All Item Groups',
    'Belts': 'Products',
    'Wallets': 'Products',
    'Raw Material': 'All Item Groups',
  };

  /// Customer → its group, and template → the groups of its variants; null
  /// makes the lookup fail.
  Map<String, String>? groupOf = const {
    'ACME': 'Retail',
    'BOLT': 'Wholesale',
    'CADE': 'Boutique',
  };
  Map<String, List<String>>? variantGroupsOf = const {
    'TPL-A': ['Belts'],
    'TPL-B': ['Wallets', 'Raw Material'],
  };

  /// The group lookups: doctype and the members asked about.
  final groupLookups = <String>[];
  final treeReads = <String>[];

  /// When set, the Customer group lookup waits for it.
  Completer<void>? gate;

  @override
  Future<List<String>> searchLinkOptions(
    String doctype, {
    String query = '',
    int limit = 20,
    Map<String, dynamic>? filters,
  }) async {
    linkSearches.add((doctype, query, filters));
    return switch (doctype) {
      'Customer' => const ['ACME', 'BOLT'],
      'Item Group' => const ['Belts', 'Wallets', 'Raw Material'],
      _ => const ['Retail', 'Wholesale', 'Export'],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getList(
    String? positional, {
    String? doctype,
    Map<String, dynamic>? filters,
    List<String>? fields,
    int limit = 20,
    String orderBy = 'modified desc',
    String? groupBy = '',
    String? filterDoctype,
  }) async {
    expect(limit, 0, reason: 'every row is needed');
    List<Map<String, dynamic>> tree(Map<String, String?>? map, String parent) {
      treeReads.add(doctype!);
      expect(fields, ['name', parent]);
      return [
        for (final e in (map ?? const <String, String?>{}).entries)
          {'name': e.key, parent: e.value},
      ];
    }

    switch (doctype) {
      case 'Customer Group':
        return tree(customerGroupTree, 'parent_customer_group');
      case 'Item Group':
        return tree(itemGroupTree, 'parent_item_group');
      case 'Customer':
        expect(fields, ['name', 'customer_group']);
        expect(groupBy, '');
        final names = List<String>.from((filters!['name'] as List)[1] as List);
        groupLookups.add('Customer: ${names.join(', ')}');
        await gate?.future;
        final map = groupOf;
        // The real getList answers a failure with no rows.
        if (map == null) return const [];
        return [
          for (final n in names)
            if (map[n] != null) {'name': n, 'customer_group': map[n]},
        ];
      case 'Item':
        expect(fields, ['variant_of', 'item_group']);
        expect(groupBy, 'variant_of, item_group');
        final names =
            List<String>.from((filters!['variant_of'] as List)[1] as List);
        groupLookups.add('Item: ${names.join(', ')}');
        final map = variantGroupsOf;
        if (map == null) return const [];
        return [
          for (final n in names)
            for (final g in map[n] ?? const <String>[])
              {'variant_of': n, 'item_group': g},
        ];
    }
    throw StateError('unexpected getList on $doctype');
  }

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

  Future<void> deleteChip(WidgetTester tester, String value) async {
    final icon = find.descendant(
        of: find.widgetWithText(InputChip, value),
        matching: find.byIcon(Icons.clear));
    await tester.ensureVisible(icon);
    await tester.tap(icon);
    await tester.pumpAndSettle();
  }

  Future<void> tapAdd(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('Customer Groups comes before Customers', (tester) async {
    await open(tester);
    expect(tester.getTopLeft(find.text('Customer Groups')).dy,
        lessThan(tester.getTopLeft(find.text('Customers')).dy));
    // No hint while neither narrows the other.
    expect(find.text('Only customers in the chosen groups'), findsNothing);
    expect(find.text('Only groups that hold a chosen customer'), findsNothing);
    expect(find.text('Only templates in the chosen item groups'), findsNothing);
    expect(find.text('Only groups that hold variants of a chosen template'),
        findsNothing);
  });

  testWidgets('a chosen group limits the customer picker, sub-groups included',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    await open(tester);
    await tapAdd(tester, 'Add customers');
    expect(api.linkSearches.last.$1, 'Customer');
    expect(api.linkSearches.last.$3, isNull);
    expect(api.treeReads, isEmpty);
    await tester.tap(find.text('ACME'));
    await tester.pumpAndSettle();
    expect(c.customers, ['ACME']);

    c.customers.clear();
    c.customerGroups.assignAll(['Retail', 'Export']);
    await tester.pump();
    expect(find.text('Only customers in the chosen groups'), findsOneWidget);
    api.linkSearches.clear();
    await tapAdd(tester, 'Add customers');
    expect(api.linkSearches, isNotEmpty);
    for (final (doctype, _, filters) in api.linkSearches) {
      expect(doctype, 'Customer');
      // Boutique is under Retail.
      expect(filters, {
        'customer_group': ['in', ['Boutique', 'Export', 'Retail']],
      });
    }
    // The tree is read once for the sheet.
    expect(api.treeReads, ['Customer Group']);
  });

  testWidgets('without the tree the customer picker uses the chosen groups',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    api.customerGroupTree = null;
    c.customerGroups.assignAll(['Retail']);
    await open(tester);
    await tapAdd(tester, 'Add customers');
    expect(api.linkSearches.last.$3, {
      'customer_group': ['in', ['Retail']],
    });
  });

  testWidgets('chosen customers limit the group picker', (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.customers.assignAll(['BOLT', 'CADE']);
    await open(tester);
    expect(
        find.text('Only groups that hold a chosen customer'), findsOneWidget);
    await tapAdd(tester, 'Add customer groups');
    // The customers' groups are read once and no other group is offered.
    expect(api.groupLookups, ['Customer: BOLT, CADE']);
    expect(api.linkSearches.where((s) => s.$1 == 'Customer Group'), isEmpty);
    // Their own groups, and the groups above: a parent group matches too.
    expect(find.text('Boutique'), findsOneWidget);
    expect(find.text('Retail'), findsOneWidget);
    expect(find.text('Wholesale'), findsOneWidget);
    expect(find.text('All Customer Groups'), findsOneWidget);
    expect(find.text('Export'), findsNothing);

    await tester.enterText(find.byType(TextField).last, 'whole');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Retail'), findsNothing);
    expect(api.groupLookups.length, 1);
    await tester.tap(find.text('Wholesale'));
    await tester.pumpAndSettle();
    expect(c.customerGroups, ['Wholesale']);
    // CADE is in Boutique, outside Wholesale: removed, and said so.
    expect(c.customers, ['BOLT']);
    expect(find.text('Removed, not in the chosen groups: CADE'), findsOneWidget);
  });

  testWidgets('a failed group lookup offers every group and removes nothing',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.customers.assignAll(['ACME']);
    api.groupOf = null;
    await open(tester);
    await tapAdd(tester, 'Add customer groups');
    expect(api.linkSearches.last.$1, 'Customer Group');
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(c.customerGroups, ['Export']);
    expect(c.customers, ['ACME']);
    expect(find.textContaining('Removed'), findsNothing);
  });

  testWidgets('a parent group keeps the customers of its sub-groups',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.customers.assignAll(['ACME', 'BOLT', 'CADE']);
    await open(tester);
    await tapAdd(tester, 'Add customer groups');
    await tester.tap(find.text('Retail'));
    await tester.pumpAndSettle();
    // ACME is in Retail and CADE in Boutique, under Retail.
    expect(c.customers, ['ACME', 'CADE']);
    expect(find.text('Removed, not in the chosen groups: BOLT'), findsOneWidget);

  });

  testWidgets('without the tree nothing is removed', (tester) async {
    final c = Get.find<PosDnItemRateController>();
    api.customerGroupTree = null;
    c.customerGroups.assignAll(['Retail', 'Export']);
    c.customers.assignAll(['ACME', 'BOLT', 'CADE']);
    await open(tester);
    await deleteChip(tester, 'Export');
    // CADE (Boutique) may be under Retail and BOLT may not: neither is known.
    expect(c.customers, ['ACME', 'BOLT', 'CADE']);
    expect(find.textContaining('Removed'), findsNothing);

    // The tree is read again at the next change, and then BOLT goes.
    api.customerGroupTree = const {
      'Retail': null,
      'Boutique': 'Retail',
      'Wholesale': null,
      'Export': null,
    };
    c.customerGroups.add('Export');
    await tester.pump();
    await deleteChip(tester, 'Export');
    expect(c.customers, ['ACME', 'CADE']);
  });

  testWidgets('Run Report waits for the check, which uses the lists as they are',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.customerGroups.assignAll(['Retail', 'Wholesale']);
    c.customers.assignAll(['ACME', 'BOLT', 'CADE']);
    await open(tester);
    FilledButton run() => tester.widget<FilledButton>(
        find.ancestor(of: find.text('Run Report'), matching: find.byType(FilledButton)));
    expect(run().onPressed, isNotNull);

    final gate = Completer<void>();
    api.gate = gate;
    final icon = find.descendant(
        of: find.widgetWithText(InputChip, 'Retail'),
        matching: find.byIcon(Icons.clear));
    await tester.tap(icon);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // The read is out: the button is busy and cannot be pressed.
    expect(find.text('Checking filters…'), findsOneWidget);
    expect(find.text('Run Report'), findsNothing);
    final busy = tester.widget<FilledButton>(find.ancestor(
        of: find.text('Checking filters…'),
        matching: find.byType(FilledButton)));
    expect(busy.onPressed, isNull);

    // Meanwhile the user removes ACME, which the check would have removed.
    c.customers.remove('ACME');
    gate.complete();
    await tester.pumpAndSettle();
    expect(c.customers, ['BOLT']);
    // Only CADE was removed by the check.
    expect(find.text('Removed, not in the chosen groups: CADE'), findsOneWidget);
    expect(run().onPressed, isNotNull);
  });

  testWidgets('removing a group removes the customers only it held',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.customerGroups.assignAll(['Retail', 'Wholesale']);
    c.customers.assignAll(['ACME', 'BOLT']);
    await open(tester);
    await deleteChip(tester, 'Wholesale');
    expect(c.customerGroups, ['Retail']);
    expect(c.customers, ['ACME']);
    expect(find.text('Removed, not in the chosen groups: BOLT'), findsOneWidget);

    // The note goes with the next change to the list.
    await deleteChip(tester, 'ACME');
    expect(find.textContaining('Removed'), findsNothing);
  });

  testWidgets('chosen item groups limit the template picker', (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.itemGroups.assignAll(['Products']);
    await open(tester);
    expect(
        find.text('Only templates in the chosen item groups'), findsOneWidget);
    await tapAdd(tester, 'Add template item');
    expect(api.searches, isNotEmpty);
    for (final (doctype, _, filters) in api.searches) {
      expect(doctype, 'Item');
      expect(filters, {
        'has_variants': 1,
        'item_group': ['in', ['Belts', 'Products', 'Wallets']],
      });
    }
  });

  testWidgets('chosen templates limit the item group picker', (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.variantOfs.assignAll(['TPL-A', 'TPL-B']);
    await open(tester);
    expect(find.text('Only groups that hold variants of a chosen template'),
        findsOneWidget);
    await tapAdd(tester, 'Add item groups');
    expect(api.groupLookups, ['Item: TPL-A, TPL-B']);
    expect(api.linkSearches.where((s) => s.$1 == 'Item Group'), isEmpty);
    // The groups of the variants, and the groups above them.
    for (final g in ['Belts', 'Wallets', 'Raw Material', 'Products']) {
      expect(find.text(g), findsOneWidget);
    }
    expect(find.text('All Item Groups'), findsOneWidget);

    await tester.tap(find.text('Belts'));
    await tester.pumpAndSettle();
    expect(c.itemGroups, ['Belts']);
    // TPL-B has variants in Wallets and Raw Material only.
    expect(c.variantOfs, ['TPL-A']);
    expect(
        find.text('Removed, no variants in the chosen item groups: TPL-B'),
        findsOneWidget);
  });

  testWidgets('a template stays while one of its variants is in the groups',
      (tester) async {
    final c = Get.find<PosDnItemRateController>();
    c.itemGroups.assignAll(['Belts', 'Raw Material']);
    c.variantOfs.assignAll(['TPL-A', 'TPL-B', 'TPL-NEW']);
    await open(tester);
    await deleteChip(tester, 'Belts');
    // TPL-B: Raw Material. TPL-NEW: nothing known, so it is kept.
    expect(c.variantOfs, ['TPL-B', 'TPL-NEW']);
    expect(
        find.text('Removed, no variants in the chosen item groups: TPL-A'),
        findsOneWidget);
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
