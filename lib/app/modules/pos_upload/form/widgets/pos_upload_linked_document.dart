import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_action_button.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_form_parts.dart';

/// The Delivery Note or Stock Entry that delivers the order, or why there is
/// none to show.
class PosUploadLinkedDocument extends StatelessWidget {
  const PosUploadLinkedDocument({super.key, required this.controller});

  final PosUploadFormController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    // Status ramp inks (x700 light / x300 dark): the x500 bases fall below
    // 4.5:1 as banner text on light surfaces.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final orangeInk = isDark ? AppColors.orange300 : AppColors.orange700;
    final greenInk = isDark ? AppColors.green300 : AppColors.green700;
    final link = controller.linkedDeliveryNote.value;
    if (controller.isLoadingLinked.value) {
      return PosUploadStatusBanner(
        icon: Icons.sync,
        color: orangeInk,
        text: 'Fetching linked document…',
        isSpinning: true,
      );
    }
    if (link?.notice case final notice?) {
      return PosUploadStatusBanner(
        icon: Icons.local_shipping_outlined,
        color: orangeInk,
        text: notice,
      );
    }
    final type = controller.linkedDocType.value;
    final name = controller.linkedDocName.value;
    if (type == LinkedDocType.none || name.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDelivery = type == LinkedDocType.deliveryNote;
    return PosUploadStatusBanner(
      icon: isDelivery
          ? Icons.local_shipping_outlined
          : Icons.inventory_2_outlined,
      color: greenInk,
      text: '${isDelivery ? 'Delivery Note' : 'Stock Entry'}: $name',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isDelivery && link != null)
            StatusPill(
              status: link.isDraft ? 'Draft' : 'Submitted',
              compact: true,
              wrapLabel: true,
            ),
          Icon(Icons.chevron_right, size: 16, color: greenInk),
        ],
      ),
      onTap: () => isDelivery
          ? openPosUploadDeliveryNote(name)
          : GlobalSnackbar.info(message: 'Navigate to $name'),
    );
  });
}
