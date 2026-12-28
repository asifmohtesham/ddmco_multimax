import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/workflow_action_sheet.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_next_step.dart';

/// A delivery action of the server: filled when it is the main one, outlined
/// otherwise.
class PosUploadActionButton extends StatelessWidget {
  const PosUploadActionButton({
    super.key,
    required this.controller,
    required this.action,
    this.primary = false,
  });

  final PosUploadFormController controller;
  final WorkflowAction action;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scheme = context.scheme;
    final route = ModalRoute.of(context);
    return Obx(() {
      final applying = controller.isApplyingDeliveryAction(action);
      return AsyncFilledButton(
        busy: controller.deliveryActionBusy,
        enabled: controller.deliveryActionsReady,
        showSpinnerWhenBusy: () => controller.isApplyingDeliveryAction(action),
        label: action.label,
        icon: Icon(workflowActionIcon(action.icon), size: 18),
        style: primary
            ? FilledButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                // The one at work keeps its colour.
                disabledBackgroundColor: applying ? colors.primary : null,
                disabledForegroundColor: applying ? colors.onPrimary : null,
              )
            : FilledButton.styleFrom(
                backgroundColor: scheme.fg,
                foregroundColor: scheme.text,
                disabledBackgroundColor: scheme.fg,
                disabledForegroundColor: scheme.textMuted,
                side: BorderSide(color: scheme.border),
              ),
        onPressed: () => controller.runDeliveryAction(
          action,
          (options) =>
              showWorkflowActionSheet(context, action, options: options),
          isFormCurrent: () => context.mounted && (route?.isCurrent ?? true),
        ),
      );
    });
  }
}

/// The one button the order needs next, or null: read the actions again, the
/// main action, or the Delivery Note still being prepared. Read it inside an
/// `Obx`.
Widget? posUploadMainButton(PosUploadFormController controller) {
  if (controller.deliveryActionDiscoveryFailed.value) {
    return AsyncFilledButton(
      busy: controller.deliveryActionBusy,
      onPressed: controller.retryDeliveryActions,
      icon: const Icon(Icons.refresh, size: 18),
      label: 'Try again',
    );
  }
  final primary = primaryDeliveryAction(controller.deliveryActions);
  if (primary != null) {
    return PosUploadActionButton(
      key: ValueKey(primary),
      controller: controller,
      action: primary,
      primary: true,
    );
  }
  final note = controller.linkedDeliveryNote.value?.name;
  if (controller.posUpload.value?.status != 'In Progress' || note == null) {
    return null;
  }
  return FilledButton.icon(
    onPressed: () => openPosUploadDeliveryNote(note),
    icon: const Icon(Icons.description_outlined, size: 18),
    label: const Text('Open Delivery Note'),
  );
}

void openPosUploadDeliveryNote(String name) => Get.toNamed<void>(
  AppRoutes.DELIVERY_NOTE_FORM,
  arguments: {'name': name, 'mode': 'edit'},
);
