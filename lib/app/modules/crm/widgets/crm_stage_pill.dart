import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';

/// `(500, 700, 300)` for a colour name used by Frappe CRM stages.
(Color, Color, Color) crmStageRamp(String color) => switch (color) {
  'blue' => (AppColors.blue500, AppColors.blue700, AppColors.blue300),
  'cyan' || 'teal' => (AppColors.cyan500, AppColors.cyan700, AppColors.cyan300),
  'green' => (AppColors.green500, AppColors.green700, AppColors.green300),
  'red' || 'pink' => (AppColors.red500, AppColors.red700, AppColors.red300),
  'orange' ||
  'amber' => (AppColors.orange500, AppColors.orange700, AppColors.orange300),
  'yellow' => (AppColors.yellow500, AppColors.yellow700, AppColors.yellow300),
  'violet' ||
  'purple' => (AppColors.purple500, AppColors.purple700, AppColors.purple300),
  _ => (AppColors.gray500, AppColors.gray700, AppColors.gray300),
};

/// A lead or deal stage in the colour set for it in Desk, drawn as StatusPill
/// draws a status.
class CrmStagePill extends StatelessWidget {
  const CrmStagePill({super.key, required this.label, this.color = ''});

  final String label;
  final String color;

  @override
  Widget build(BuildContext context) {
    final (base, light, dark) = crmStageRamp(color);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.4,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          base.withValues(alpha: 0.13),
          context.scheme.fg,
        ),
        border: Border.all(color: base.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDark ? dark : light,
        ),
      ),
    );
  }
}
