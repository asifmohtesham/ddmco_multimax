import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_open_age.dart';

/// Count and total amount of every POS Upload the "open too long" quick
/// filter matches, shown above the list in place of the loaded-row count.
/// Shows no figure while loading or after a failure, never a page's sum.
class PosUploadOpenAgeBar extends StatelessWidget {
  const PosUploadOpenAgeBar({super.key});

  @override
  Widget build(BuildContext context) {
    final PosUploadController controller = Get.find();
    final scheme = context.scheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.orange300 : AppColors.orange700;
    final textTheme = Theme.of(context).textTheme;

    return Obx(() {
      final days = controller.openAgeDays;
      if (days == null) return const SizedBox.shrink();
      final totals = controller.openAgeTotals.value;
      final Widget figures;
      if (totals != null) {
        final noun = totals.count == 1 ? 'upload' : 'uploads';
        figures = Row(
          children: [
            Expanded(
              child: Text(
                '${totals.count} $noun open longer than $days days',
                key: const ValueKey('open-age-count'),
                style: textTheme.bodyMedium?.copyWith(color: scheme.text),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              FormattingHelper.formatAmount(totals.amount),
              key: const ValueKey('open-age-amount'),
              style: textTheme.titleSmall?.copyWith(
                color: scheme.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );
      } else if (controller.openAgeTotalsFailed.value) {
        figures = Text(
          'Total not available. Pull to refresh.',
          style: textTheme.bodyMedium?.copyWith(color: scheme.textMuted),
        );
      } else {
        figures = Row(
          children: [
            SizedBox(
              key: const ValueKey('open-age-spinner'),
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.textSubtle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Counting uploads open longer than $days days…',
              style: textTheme.bodyMedium?.copyWith(color: scheme.textMuted),
            ),
          ],
        );
      }
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.orange500.withValues(alpha: 0.13),
          border: Border.all(
            color: AppColors.orange500.withValues(alpha: 0.35),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.hourglass_bottom, size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(child: figures),
          ],
        ),
      );
    });
  }
}

/// Lets the user pick how many days count as "open too long", or turn the
/// quick filter off.
Future<void> showOpenAgeDaysPicker(
  BuildContext context,
  PosUploadController controller,
) async {
  final current = controller.openAgeDays;
  final picked = await showDialog<int>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Open longer than'),
      children: [
        for (final days in PosUploadOpenAge.dayChoices)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, days),
            child: Row(
              children: [
                Expanded(child: Text('$days days')),
                if (days == current) const Icon(Icons.check, size: 20),
              ],
            ),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, 0),
          child: const Text('Turn off'),
        ),
      ],
    ),
  );
  if (picked == null) return;
  controller.setOpenAge(picked == 0 ? null : picked);
}
