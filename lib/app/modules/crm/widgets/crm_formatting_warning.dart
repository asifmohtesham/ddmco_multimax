import 'package:flutter/material.dart';

/// Shown when the text being edited had formatting that saving will drop.
class CrmFormattingWarning extends StatelessWidget {
  const CrmFormattingWarning({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      'Saving replaces the formatting made in Desk with plain text.',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
