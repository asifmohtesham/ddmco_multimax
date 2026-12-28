// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';

/// Says on the Items tab when the figures may leave out what the Delivery
/// Note's other Packing Slips hold. Nothing while they are counted.
class PackingSlipOtherSlipsBanner extends GetView<PackingSlipFormController> {
  const PackingSlipOtherSlipsBanner({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final state = controller.otherSlips.value;
    final text = switch (state) {
      OtherSlipsState.none || OtherSlipsState.counted => null,
      OtherSlipsState.loading =>
        'Checking what the other Packing Slips of this Delivery Note hold…',
      OtherSlipsState.stale =>
        'The other Packing Slips could not be read again. '
            'Quantities may be out of date.',
      OtherSlipsState.denied =>
        'You may not read the other Packing Slips of this Delivery Note. '
            'What their drafts hold is not counted.',
      OtherSlipsState.failed =>
        'The other Packing Slips could not be read. '
            'What their drafts hold is not counted.',
    };
    if (text == null) return const SizedBox.shrink();

    final loading = state == OtherSlipsState.loading;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = loading
        ? context.scheme.textMuted
        : (isDark ? AppColors.orange300 : AppColors.orange700);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: loading
            ? context.scheme.subtle
            : AppColors.orange500.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
        border: loading
            ? null
            : Border.all(color: AppColors.orange500.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          if (loading)
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: ink),
            )
          else
            Icon(Icons.warning_amber_rounded, size: 18, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
          if (state == OtherSlipsState.stale || state == OtherSlipsState.failed)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: AsyncFilledButton(
                busy: controller.isRetryingOtherSlips,
                onPressed: controller.retryOtherSlips,
                icon: const Icon(Icons.refresh, size: 18),
                label: 'Retry',
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.orange300
                      : AppColors.orange700,
                  foregroundColor: isDark
                      ? const Color(0xFF15191D)
                      : Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  });
}
