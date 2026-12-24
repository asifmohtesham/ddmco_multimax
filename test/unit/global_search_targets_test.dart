import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/global_search_targets.dart';
import 'package:multimax/app/data/routes/app_routes.dart';

GlobalSearchTarget _byDoctype(String d) =>
    kGlobalSearchTargets.firstWhere((t) => t.doctype == d);

void main() {
  group('kGlobalSearchTargets', () {
    test('has no duplicate doctypes', () {
      final seen = kGlobalSearchTargets.map((t) => t.doctype).toSet();
      expect(seen.length, kGlobalSearchTargets.length);
    });

    test('every target has a non-empty route and label', () {
      for (final t in kGlobalSearchTargets) {
        expect(t.route, isNotEmpty, reason: '${t.doctype} route');
        expect(t.label, isNotEmpty, reason: '${t.doctype} label');
      }
    });

    test('Item argsFor uses itemCode key', () {
      expect(_byDoctype('Item').argsFor('FG-1'), {'itemCode': 'FG-1'});
      expect(_byDoctype('Item').route, AppRoutes.ITEM_FORM);
    });

    test('view-mode doctypes pass name + mode:view', () {
      for (final d in const [
        'Delivery Note', 'Purchase Receipt', 'Stock Entry', 'Purchase Order',
        'Packing Slip', 'Material Request', 'POS Upload', 'Work Order',
      ]) {
        expect(_byDoctype(d).argsFor('X'), {'name': 'X', 'mode': 'view'},
            reason: d);
      }
    });

    test('Pricing Rule opens its form in edit mode', () {
      expect(_byDoctype('Pricing Rule').route, AppRoutes.PRICING_RULE_FORM);
      expect(_byDoctype('Pricing Rule').argsFor('PRLE-1'),
          {'name': 'PRLE-1', 'mode': 'edit'});
    });

    test('every target is discoverable except the opt-outs', () {
      expect(
        kGlobalSearchTargets
            .where((t) => !t.discoverable)
            .map((t) => t.doctype),
        ['Item Price', 'CRM Task'],
      );
    });

    test('CRM records open their own forms', () {
      for (final (doctype, route) in const [
        ('CRM Lead', AppRoutes.CRM_LEAD_FORM),
        ('CRM Deal', AppRoutes.CRM_DEAL_FORM),
        ('CRM Task', AppRoutes.CRM_TASK_FORM),
      ]) {
        expect(searchTargetForDoctype(doctype)!.route, route);
        expect(searchTargetForDoctype(doctype)!.argsFor('X'),
            {'name': 'X', 'mode': 'view'});
      }
    });

    test('Batch opens in edit mode', () {
      expect(_byDoctype('Batch').argsFor('B-1'), {'name': 'B-1', 'mode': 'edit'});
      expect(_byDoctype('Batch').route, AppRoutes.BATCH_FORM);
    });

    test('Job Card and BOM pass name only', () {
      expect(_byDoctype('Job Card').argsFor('JC-1'), {'name': 'JC-1'});
      expect(_byDoctype('BOM').argsFor('BOM-1'), {'name': 'BOM-1'});
    });
  });

  group('searchNavArgsFor', () {
    test('Delivery Note form route gets the canonical name+mode map', () {
      // Regression: DocTypeSearchDelegate used to pass a bare String id,
      // which DeliveryNoteFormController indexed with ['name'] → runtime
      // "type 'String' is not a subtype of type 'int' of 'index'".
      expect(
        searchNavArgsFor(AppRoutes.DELIVERY_NOTE_FORM, 'MAT-DN-00001'),
        {'name': 'MAT-DN-00001', 'mode': 'view'},
      );
    });

    test('Purchase Receipt and POS Upload form routes get name+mode maps', () {
      expect(
        searchNavArgsFor(AppRoutes.PURCHASE_RECEIPT_FORM, 'MAT-PRE-1'),
        {'name': 'MAT-PRE-1', 'mode': 'view'},
      );
      expect(
        searchNavArgsFor(AppRoutes.POS_UPLOAD_FORM, 'PU-1'),
        {'name': 'PU-1', 'mode': 'view'},
      );
    });

    test('Item form route keeps the itemCode key', () {
      expect(
        searchNavArgsFor(AppRoutes.ITEM_FORM, 'FG-1'),
        {'itemCode': 'FG-1'},
      );
    });

    test('Batch form route opens in edit mode', () {
      expect(
        searchNavArgsFor(AppRoutes.BATCH_FORM, 'B-1'),
        {'name': 'B-1', 'mode': 'edit'},
      );
    });

    test('ToDo form route gets the canonical name+mode map', () {
      expect(
        searchNavArgsFor(AppRoutes.TODO_FORM, 'TD-1'),
        {'name': 'TD-1', 'mode': 'view'},
      );
    });

    test('unregistered route falls back to the bare id', () {
      expect(searchNavArgsFor(AppRoutes.LOGIN, 'TD-1'), 'TD-1');
    });
  });

  group('kDiscoverableSearchTargets', () {
    // The registry does two jobs: routing (open a hit) and browsing (offer the
    // doctype in a cross-doctype list). Item Price needs the first without the
    // second — its names are random hashes, so it is noise beside other
    // doctypes' hits, but its own list screen still has to open one.
    test('drops the non-discoverable targets but keeps the rest', () {
      expect(
        kDiscoverableSearchTargets.any((t) => t.doctype == 'Item Price'),
        isFalse,
      );
      expect(
        kDiscoverableSearchTargets.map((t) => t.doctype),
        containsAll(const ['Item', 'Delivery Note', 'Pricing Rule']),
      );
      expect(kDiscoverableSearchTargets.length,
          kGlobalSearchTargets.length - 2);
    });

    test('Item Price stays routable — a hit must open, not crash', () {
      // searchNavArgsFor falls back to the bare id for an unregistered route,
      // and ItemPriceFormController reads Get.arguments['name'].
      expect(
        searchNavArgsFor(AppRoutes.ITEM_PRICE_FORM, 'a1b2c3d4'),
        {'name': 'a1b2c3d4', 'mode': 'edit'},
      );
    });
  });

  group('searchTargetForDoctype', () {
    test('resolves a registered doctype to its target', () {
      final target = searchTargetForDoctype('Delivery Note');
      expect(target, isNotNull);
      expect(target!.route, AppRoutes.DELIVERY_NOTE_FORM);
    });

    test('returns null for an unregistered doctype', () {
      expect(searchTargetForDoctype('Sales Invoice'), isNull);
    });
  });
}
