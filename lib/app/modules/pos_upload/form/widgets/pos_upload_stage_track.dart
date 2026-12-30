import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/providers/delivery_note_provider.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_customer_note.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_next_step.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_action_button.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';

/// The track to draw, or null when the status has no place on it (Cancelled,
/// or one this app does not know): the status then stands alone, as text.
OrderProgress? _onTrack(PosUploadFormController controller) {
  final progress = controller.orderProgress;
  return progress == null || progress.cancelled || progress.step == 0
      ? null
      : progress;
}

/// What the system covers at the sides: on a phone on its side the navigation
/// bar and the camera. Colours still fill the full width.
EdgeInsets sideInsets(BuildContext context) {
  final insets = MediaQuery.paddingOf(context);
  return EdgeInsets.only(left: insets.left, right: insets.right);
}

/// Where the order is, and whose it is.
class PosUploadStageTrack extends StatelessWidget {
  const PosUploadStageTrack({super.key, required this.controller});

  final PosUploadFormController controller;

  /// From this width, a tablet or a phone on its side, the stages stand next to
  /// each other; below it, one under the other.
  static const double wideFrom = 600;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideFrom;

  @override
  Widget build(BuildContext context) => Obx(() {
    final upload = controller.posUpload.value;
    if (upload == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final scheme = context.scheme;
    final progress = _onTrack(controller);
    final note = posUploadCustomerNote(upload);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s4) + sideInsets(context),
      decoration: BoxDecoration(
        color: scheme.fg,
        border: Border(bottom: BorderSide(color: scheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // With large text the step goes under the status.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s2,
              runSpacing: AppSpace.s1,
              children: [
                StatusPill.posUpload(status: upload.status),
                if (progress != null)
                  Text(
                    'Step ${progress.step} of ${progress.stages.length}',
                    style: text.bodySmall?.copyWith(color: scheme.textMuted),
                  ),
              ],
            ),
          ),
          if (progress != null) ...[
            const SizedBox(height: AppSpace.s3),
            isWide(context)
                ? OrderStepper(progress: progress)
                : OrderSteps(progress: progress),
          ],
          if (upload.customer.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s3),
            Text(
              upload.customer,
              style: text.titleMedium?.copyWith(
                color: scheme.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (note != null)
            Text(
              note.text,
              style: text.bodySmall?.copyWith(
                color: note.warning ? context.warningInk : scheme.textMuted,
              ),
            ),
        ],
      ),
    );
  });
}

/// What needs attention, then what to do next with every action the server
/// offers.
class PosUploadNextStepCard extends StatelessWidget {
  const PosUploadNextStepCard({
    super.key,
    required this.controller,
    required this.onChangeStatus,
  });

  final PosUploadFormController controller;

  /// Shows the Status field.
  final VoidCallback onChangeStatus;

  @override
  Widget build(BuildContext context) => Obx(() {
    final upload = controller.posUpload.value;
    if (upload == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final scheme = context.scheme;
    final failed = controller.deliveryActionDiscoveryFailed.value;
    final actions = controller.deliveryActions.toList();
    final primary = primaryDeliveryAction(actions);
    final progress = controller.orderProgress;
    final step = posUploadNextStep(
      upload: upload,
      progress: progress,
      primary: primary,
    );
    final title = failed ? 'Delivery actions not loaded' : step.title;
    final detail = failed
        ? 'Check the connection, then try again.'
        : step.detail;
    final main = posUploadMainButton(controller);
    final others = [
      for (final action in actions)
        if (action != primary)
          PosUploadActionButton(
            key: ValueKey(action),
            controller: controller,
            action: action,
          ),
      if (!failed && actions.isEmpty && controller.canEditStatus)
        OutlinedButton.icon(
          onPressed: onChangeStatus,
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Change status'),
        ),
    ];
    final refused = controller.deliveryActionNotice.value;
    final warning = progress?.warning ?? '';
    final reason = upload.returnReason;
    final link = controller.linkedDeliveryNote.value;
    final unread =
        link?.status == PosUploadDeliveryNoteStatus.ambiguous ||
            link?.status == PosUploadDeliveryNoteStatus.unavailable
        ? link?.notice
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s4,
        AppSpace.s3,
        AppSpace.s4,
        AppSpace.s3,
      ),
      child: Column(
        children: [
          if (refused != null)
            _Notice(
              refused,
              serious: true,
              onDismiss: () => controller.deliveryActionNotice.value = null,
            ),
          if (reason != null && upload.status == 'To Deliver')
            _Notice('Returned: $reason'),
          if (warning.isNotEmpty && !progress!.cancelled) _Notice(warning),
          if (unread != null) _Notice(unread),
          Container(
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.fg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        step.heading,
                        style: text.bodySmall?.copyWith(
                          color: scheme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        style: text.titleLarge?.copyWith(
                          color: scheme.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (detail != null)
                        Text(
                          detail,
                          style: text.bodySmall?.copyWith(
                            color: scheme.textMuted,
                          ),
                        ),
                      if (main != null) ...[
                        const SizedBox(height: AppSpace.s3),
                        main,
                      ],
                      if (others.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.s2),
                        Wrap(spacing: 8, children: others),
                      ],
                    ],
                  ),
                ),
                // Always there, so that the card keeps its height.
                SizedBox(
                  height: 2,
                  child: controller.deliveryActionsReady || failed
                      ? null
                      : const LinearProgressIndicator(
                          semanticsLabel: 'Loading actions',
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  });
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.serious = false, this.onDismiss});

  final String text;
  final bool serious;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final tint = serious ? AppColors.red500 : AppColors.orange500;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = serious
        ? (dark ? AppColors.red300 : AppColors.red700)
        : context.warningInk;
    return Semantics(
      liveRegion: serious,
      container: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpace.s2),
        padding: EdgeInsets.fromLTRB(12, 10, onDismiss == null ? 12 : 0, 10),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            tint.withValues(alpha: 0.13),
            context.scheme.fg,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tint.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(
              serious ? Icons.error_outline : Icons.warning_amber_rounded,
              size: 18,
              color: ink,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onDismiss != null)
              IconButton(
                onPressed: onDismiss,
                tooltip: 'Dismiss',
                icon: Icon(Icons.close, size: 18, color: ink),
              ),
          ],
        ),
      ),
    );
  }
}

/// What stays under the header: nothing while the track is on screen, the
/// track on one line once it is gone, and the main action too once its card is
/// gone.
enum PosUploadPinned { none, track, action }

class PosUploadPinnedBar extends StatelessWidget {
  const PosUploadPinnedBar({
    super.key,
    required this.controller,
    required this.pinned,
  });

  static const double height = 56;
  static const double trackHeight = 36;

  final PosUploadFormController controller;
  final PosUploadPinned pinned;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      child: pinned == PosUploadPinned.none
          ? const SizedBox.shrink()
          : KeyedSubtree(
              key: ValueKey(pinned),
              // The strip has a fixed height; the full text is in the card.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.5,
                child: Obx(() => _bar(context)),
              ),
            ),
    ),
  );

  Widget _bar(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = context.scheme;
    final status = controller.posUpload.value?.status ?? '';
    final progress = _onTrack(controller);
    final withAction = pinned == PosUploadPinned.action;
    final name = Text(
      status,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.bodyMedium?.copyWith(
        color: scheme.text,
        fontWeight: FontWeight.w600,
      ),
    );
    final step = progress == null
        ? null
        : Text(
            '${progress.step}/${progress.stages.length}',
            semanticsLabel:
                'Step ${progress.step} of ${progress.stages.length}',
            style: text.bodySmall?.copyWith(color: scheme.textMuted),
          );
    // Under the parts of the track, where the strip has the room for a line more.
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle? style, double size) =>
        scaler.scale(style?.fontSize ?? size) * (style?.height ?? 1.4);
    final named =
        PosUploadStageTrack.isWide(context) &&
        (withAction ? line(text.bodyMedium, 14) + 4 : 0) +
                8 +
                line(text.bodySmall, 12) <=
            (withAction ? height : trackHeight) - 1;
    final button = withAction ? posUploadMainButton(controller) : null;
    return Container(
      height: withAction ? height : trackHeight,
      padding:
          const EdgeInsets.symmetric(horizontal: AppSpace.s4) +
          sideInsets(context),
      decoration: BoxDecoration(
        color: scheme.fg,
        border: Border(bottom: BorderSide(color: scheme.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: withAction
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: name),
                          if (step != null) ...[const SizedBox(width: 8), step],
                        ],
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 4),
                        OrderTrack(progress: progress, named: named),
                      ],
                    ],
                  )
                : Row(
                    children: [
                      // Beside the names the status takes only its own width.
                      if (named && progress != null)
                        name
                      else
                        Flexible(child: name),
                      if (progress != null) ...[
                        const SizedBox(width: 8),
                        step!,
                        const SizedBox(width: 12),
                        Expanded(
                          child: OrderTrack(progress: progress, named: named),
                        ),
                      ],
                    ],
                  ),
          ),
          if (button != null) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.55,
              ),
              // A long label shrinks instead of wrapping out of the strip.
              child: FittedBox(fit: BoxFit.scaleDown, child: button),
            ),
          ],
        ],
      ),
    );
  }
}
