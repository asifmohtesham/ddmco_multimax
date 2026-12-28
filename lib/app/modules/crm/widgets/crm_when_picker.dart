import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';

/// Follow-up times to choose with one tap, or any other day and time.
class CrmWhenPicker extends StatelessWidget {
  const CrmWhenPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.retry = false,
    this.enabled = true,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  /// Offers sooner times, for a customer who was not reached.
  final bool retry;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final presets = followUpPresets(now, retry: retry);
    final value = this.value;
    final isOther = value != null && !presets.any((p) => p.at == value);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Two in a row, unless large text would squeeze them.
        final columns = MediaQuery.textScalerOf(context).scale(14) > 20 ? 1 : 2;
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in presets)
                  SizedBox(
                    width: width,
                    child: CrmChoiceButton(
                      label: preset.label,
                      detail: DateFormat('HH:mm').format(preset.at),
                      selected: preset.at == value,
                      onTap: enabled ? () => onChanged(preset.at) : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            CrmChoiceButton(
              icon: Icons.edit_calendar_outlined,
              label: isOther ? crmDueLabel(value, now) : 'Another day or time',
              selected: isOther,
              onTap: enabled ? () => _pick(context, now) : null,
            ),
          ],
        );
      },
    );
  }

  Future<void> _pick(BuildContext context, DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    final start = value ?? today.add(const Duration(days: 1, hours: 10));
    final day = await showDatePicker(
      context: context,
      initialDate: start.isBefore(today) ? today : start,
      firstDate: today,
      lastDate: DateTime(2100),
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    );
    if (time == null) return;
    onChanged(DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }
}

/// One choice of a few, large enough to hit while walking.
class CrmChoiceButton extends StatelessWidget {
  const CrmChoiceButton({
    super.key,
    required this.label,
    required this.onTap,
    this.detail = '',
    this.icon,
    this.selected = false,
    this.height = 48,
  });

  final String label;
  final String detail;
  final IconData? icon;
  final bool selected;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final theme = Theme.of(context);
    final ink = onTap == null
        ? theme.disabledColor
        : selected
        ? scheme.primary
        : scheme.text;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.10), scheme.fg)
            : scheme.fg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20, color: ink),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(color: ink),
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onTap == null ? ink : scheme.textMuted,
                      ),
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
