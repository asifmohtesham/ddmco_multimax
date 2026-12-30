import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';

/// Shown until the Delivery Note is there; without it nothing can be packed.
class PackingSlipNoteState extends GetView<PackingSlipFormController> {
  const PackingSlipNoteState({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    if (controller.linkedDeliveryNote.value != null) {
      return const SizedBox.shrink();
    }
    if (controller.isLoadingNote.value) {
      return const Padding(
        padding: EdgeInsets.all(AppSpace.s8),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!controller.noteFailed.value) return const SizedBox.shrink();
    return FormEmptyState(
      icon: Icons.cloud_off_outlined,
      message:
          'The Delivery Note could not be read, so what is still to pack '
          'is not known.',
      action: AsyncFilledButton(
        busy: controller.isLoadingNote,
        onPressed: () => controller.fetchLinkedDeliveryNote(
          controller.packingSlip.value!.deliveryNote,
        ),
        icon: const Icon(Icons.refresh, size: 18),
        label: 'Retry',
      ),
    );
  });
}
