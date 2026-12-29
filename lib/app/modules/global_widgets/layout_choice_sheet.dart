import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';

/// One of the layouts a user can give a form.
class LayoutChoice<T> {
  const LayoutChoice({
    required this.value,
    required this.label,
    required this.description,
    required this.sketch,
  });

  final T value;
  final String label;
  final String description;

  /// What [LayoutSketch] draws under the header.
  final List<Widget> Function(AppScheme scheme) sketch;
}

/// Lets the user pick how a form is laid out; null when they close it.
Future<T?> showLayoutChoice<T>({
  required String title,
  required T current,
  required List<LayoutChoice<T>> choices,
}) => Get.bottomSheet<T>(
  SheetStatusBarGap(
    child: _LayoutChoiceSheet<T>(
      title: title,
      current: current,
      choices: choices,
    ),
  ),
  isScrollControlled: true,
);

class _LayoutChoiceSheet<T> extends StatelessWidget {
  const _LayoutChoiceSheet({
    required this.title,
    required this.current,
    required this.choices,
  });

  final String title;
  final T current;
  final List<LayoutChoice<T>> choices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = choices.length == 2 ? 'Both' : 'All of them';
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Only for you, on this phone. $all do the same things.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.scheme.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              for (final choice in choices) _option(context, choice),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(BuildContext context, LayoutChoice<T> choice) {
    final scheme = context.scheme;
    final theme = Theme.of(context);
    final isCurrent = choice.value == current;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: isCurrent,
        button: true,
        child: Material(
          color: scheme.fg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(
              color: isCurrent ? scheme.primary : scheme.border,
              width: isCurrent ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).pop(choice.value),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  LayoutSketch(children: choice.sketch(scheme)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(choice.label, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          choice.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isCurrent
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: isCurrent ? scheme.primary : scheme.textSubtle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small drawing of a layout: the header over [children].
class LayoutSketch extends StatelessWidget {
  const LayoutSketch({super.key, required this.children});

  final List<Widget> children;

  static Widget box(
    double height,
    Color color, {
    double width = double.infinity,
  }) => Container(
    height: height,
    width: width,
    margin: const EdgeInsets.only(bottom: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return ExcludeSemantics(
      child: Container(
        width: 58,
        height: 84,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: scheme.border),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Column(
          children: [
            Container(height: 12, color: scheme.primary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 1),
                child: Column(children: children),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
