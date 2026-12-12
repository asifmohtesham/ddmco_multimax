import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/shared/item_sheet/target_rack_suggestions.dart';

void main() {
  group('rankTargetRackSuggestions', () {
    test('larger balance first, then rack name', () {
      final ranked = rankTargetRackSuggestions([
        {'rack': 'KA-WH-DXB1-114B', 'qty': 18},
        {'rack': 'KA-WH-DXB1-148B', 'qty': 480},
        {'rack': 'KA-WH-DXB1-114A', 'qty': 36},
        {'rack': 'KA-WH-DXB1-114C', 'qty': 36},
      ]);
      expect(ranked.map((s) => s.rack), [
        'KA-WH-DXB1-148B',
        'KA-WH-DXB1-114A',
        'KA-WH-DXB1-114C',
        'KA-WH-DXB1-114B',
      ]);
    });

    test('drops empty and negative racks and blank rack names', () {
      final ranked = rankTargetRackSuggestions([
        {'rack': 'A', 'qty': 0},
        {'rack': 'B', 'bal_qty': -3},
        {'rack': '', 'qty': 9},
        {'rack': 'C', 'bal_qty': 4},
      ]);
      expect(ranked, [const TargetRackSuggestion(rack: 'C', qty: 4)]);
    });

    test('sums split rows and skips rows reported in another warehouse', () {
      final ranked = rankTargetRackSuggestions([
        {'rack': 'A', 'qty': 2, 'warehouse': 'WH-DXB1 - KA'},
        {'rack': 'A', 'qty': 3},
        {'rack': 'B', 'qty': 9, 'warehouse': 'WH-WIP - KA'},
      ], warehouse: 'WH-DXB1 - KA');
      expect(ranked, [const TargetRackSuggestion(rack: 'A', qty: 5)]);
    });
  });

  group('visibleTargetRackSuggestions', () {
    final ranked = [
      for (var i = 1; i <= 7; i++)
        TargetRackSuggestion(rack: 'R$i', qty: 10.0 - i),
    ];

    test('leaves out the source rack and keeps the limit', () {
      final shown = visibleTargetRackSuggestions(ranked, sourceRack: ' R1 ');
      expect(shown.map((s) => s.rack), ['R2', 'R3', 'R4', 'R5', 'R6']);
    });

    test('no source rack yet: the first five', () {
      final shown = visibleTargetRackSuggestions(ranked);
      expect(shown.map((s) => s.rack), ['R1', 'R2', 'R3', 'R4', 'R5']);
    });
  });

  group('TargetRackSuggestionLoader', () {
    test('asks once per item and warehouse', () async {
      final calls = <String>[];
      final loader = TargetRackSuggestionLoader(({
        required String itemCode,
        String? warehouse,
      }) async {
        calls.add('$itemCode|$warehouse');
        return [
          {'rack': 'A', 'qty': 3},
          {'rack': 'B', 'qty': 8},
        ];
      });

      final first = await loader.load(itemCode: 'ITEM', warehouse: 'WH');
      expect(first.map((s) => s.rack), ['B', 'A']);
      await loader.load(itemCode: 'ITEM', warehouse: 'WH');
      await loader.load(itemCode: 'ITEM', warehouse: 'WH2');
      expect(calls, ['ITEM|WH', 'ITEM|WH2']);
    });

    test('blank warehouse asks across warehouses; blank item asks nothing',
        () async {
      final calls = <String?>[];
      final loader = TargetRackSuggestionLoader(({
        required String itemCode,
        String? warehouse,
      }) async {
        calls.add(warehouse);
        return const [];
      });
      expect(await loader.load(itemCode: ' ', warehouse: 'WH'), isEmpty);
      await loader.load(itemCode: 'ITEM', warehouse: ' ');
      expect(calls, [null]);
    });

    test('an error gives no suggestions; empty answers are asked again',
        () async {
      var calls = 0;
      final loader = TargetRackSuggestionLoader(({
        required String itemCode,
        String? warehouse,
      }) async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return const [];
      });
      expect(await loader.load(itemCode: 'ITEM'), isEmpty);
      expect(await loader.load(itemCode: 'ITEM'), isEmpty);
      expect(await loader.load(itemCode: 'ITEM'), isEmpty);
      expect(calls, 3);
    });
  });
}
