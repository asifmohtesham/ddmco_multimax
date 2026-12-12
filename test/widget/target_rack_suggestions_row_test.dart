import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/shared/item_sheet/target_rack_suggestions.dart';
import 'package:multimax/app/shared/item_sheet/widgets/target_rack_suggestions_row.dart';
import 'package:multimax/main.dart' show buildAppTheme;

Widget _host(Widget child, {Brightness brightness = Brightness.light}) {
  final scheme = brightness == Brightness.dark ? AppScheme.dark : AppScheme.light;
  return MaterialApp(
    theme: buildAppTheme(scheme, brightness),
    home: Scaffold(body: child),
  );
}

const _suggestions = [
  TargetRackSuggestion(rack: 'KA-WH-DXB1-4A', qty: 20),
  TargetRackSuggestion(rack: 'KA-WH-DXB1-1A', qty: 2.5),
];

void main() {
  testWidgets('shows each rack with its balance and taps fill the rack',
      (tester) async {
    String? picked;
    await tester.pumpWidget(_host(TargetRackSuggestionsRow(
      suggestions: _suggestions,
      loading: false,
      selectedRack: '',
      onSelected: (rack) => picked = rack,
    )));

    expect(find.text('Already stored in'), findsOneWidget);
    expect(find.textContaining('KA-WH-DXB1-4A · 20',
        findRichText: true), findsOneWidget);
    expect(find.textContaining('KA-WH-DXB1-1A · 2.5', findRichText: true),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey(
      'target_rack_suggestion_KA-WH-DXB1-1A',
    )));
    expect(picked, 'KA-WH-DXB1-1A');
  });

  testWidgets('marks the rack already in the field', (tester) async {
    await tester.pumpWidget(_host(TargetRackSuggestionsRow(
      suggestions: _suggestions,
      loading: false,
      selectedRack: 'KA-WH-DXB1-4A ',
      onSelected: (_) {},
    )));
    final chip = tester.widget<ChoiceChip>(find.byKey(const ValueKey(
      'target_rack_suggestion_KA-WH-DXB1-4A',
    )));
    expect(chip.selected, isTrue);
  });

  testWidgets('busy field: chips cannot be tapped', (tester) async {
    await tester.pumpWidget(_host(const TargetRackSuggestionsRow(
      suggestions: _suggestions,
      loading: false,
      selectedRack: '',
      onSelected: null,
    )));
    final chip = tester.widget<ChoiceChip>(find.byKey(const ValueKey(
      'target_rack_suggestion_KA-WH-DXB1-4A',
    )));
    expect(chip.onSelected, isNull);
  });

  testWidgets('loading, then nothing found', (tester) async {
    await tester.pumpWidget(_host(const TargetRackSuggestionsRow(
      suggestions: [],
      loading: true,
      selectedRack: '',
      onSelected: null,
    )));
    expect(find.text('Finding racks that hold this item…'), findsOneWidget);

    await tester.pumpWidget(_host(const TargetRackSuggestionsRow(
      suggestions: [],
      loading: false,
      selectedRack: '',
      onSelected: null,
    )));
    expect(find.text('No rack here holds this item yet. Scan any rack.'),
        findsOneWidget);
  });

  testWidgets('balance ink is the muted ink in dark mode', (tester) async {
    await tester.pumpWidget(_host(
      TargetRackSuggestionsRow(
        suggestions: _suggestions,
        loading: false,
        selectedRack: '',
        onSelected: (_) {},
      ),
      brightness: Brightness.dark,
    ));
    final rich = tester.widget<RichText>(find.descendant(
      of: find.byKey(const ValueKey('target_rack_suggestion_KA-WH-DXB1-4A')),
      matching: find.byType(RichText),
    ).first);
    TextSpan? qtySpan;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == ' · 20') qtySpan = span;
      return true;
    });
    expect(qtySpan?.style?.color, AppScheme.dark.textMuted);
  });

  test('formatQty keeps whole numbers whole', () {
    expect(TargetRackSuggestionsRow.formatQty(20), '20');
    expect(TargetRackSuggestionsRow.formatQty(2.5), '2.5');
    expect(TargetRackSuggestionsRow.formatQty(1.25), '1.25');
  });
}
