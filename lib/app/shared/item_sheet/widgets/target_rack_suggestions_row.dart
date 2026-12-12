// lib/app/shared/item_sheet/widgets/target_rack_suggestions_row.dart
// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/shared/item_sheet/target_rack_suggestions.dart';

/// The racks that already hold the item, shown under the Target Rack field.
///
/// Scanning a rack label stays the normal way to fill the field; a tap on a
/// chip fills it the same way, for when scanning is not possible. Either way
/// the rack goes through the usual target-rack check.
class TargetRackSuggestionsRow extends StatelessWidget {
  const TargetRackSuggestionsRow({
    super.key,
    required this.suggestions,
    required this.loading,
    required this.selectedRack,
    required this.onSelected,
  });

  /// Already ranked and filtered (see [visibleTargetRackSuggestions]).
  final List<TargetRackSuggestion> suggestions;

  /// The lookup is in flight.
  final bool loading;

  /// The rack now in the Target Rack field, shown as selected.
  final String selectedRack;

  /// Fills the Target Rack field; null while the field is busy.
  final ValueChanged<String>? onSelected;

  static String formatQty(double qty) => qty == qty.roundToDouble()
      ? qty.toStringAsFixed(0)
      : qty.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final caption = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: scheme.textMuted,
    );

    if (loading && suggestions.isEmpty) {
      return Padding(
        key: const ValueKey('target_rack_suggestions_loading'),
        padding: const EdgeInsets.only(top: AppSpace.s2),
        child: Row(
          children: [
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: AppSpace.s2),
            Text('Finding racks that hold this item…', style: caption),
          ],
        ),
      );
    }

    if (suggestions.isEmpty) {
      return Padding(
        key: const ValueKey('target_rack_suggestions_empty'),
        padding: const EdgeInsets.only(top: AppSpace.s2),
        child: Text(
          'No rack here holds this item yet. Scan any rack.',
          style: caption,
        ),
      );
    }

    return Padding(
      key: const ValueKey('target_rack_suggestions'),
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.place_outlined, size: 16, color: scheme.textSubtle),
              const SizedBox(width: AppSpace.s1),
              Text('Already stored in', style: caption),
            ],
          ),
          const SizedBox(height: AppSpace.s1),
          Wrap(
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s1,
            children: [
              for (final s in suggestions)
                ChoiceChip(
                  key: ValueKey('target_rack_suggestion_${s.rack}'),
                  selected: s.rack == selectedRack.trim(),
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  tooltip: '${s.rack} holds ${formatQty(s.qty)}',
                  label: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: s.rack),
                        TextSpan(
                          text: ' · ${formatQty(s.qty)}',
                          style: TextStyle(color: scheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  onSelected: onSelected == null
                      ? null
                      : (_) => onSelected!(s.rack),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
