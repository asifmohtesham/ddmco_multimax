import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/document_print_button.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_sheet.dart';
import 'package:multimax/app/modules/global_widgets/workflow_action_sheet.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_details_tab.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_export_sheet.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_items_tab.dart';

class PosUploadFormScreen extends GetView<PosUploadFormController> {
  const PosUploadFormScreen({super.key});

  static const _tabs = TabBar(
    tabs: [
      Tab(text: 'Details'),
      Tab(text: 'Items'),
    ],
  );
  static const _deliveryActionsHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    // Single outer Obx drives the AppBar title reactively (fix #5).
    return Obx(() {
      final title = controller.posUpload.value?.name.isNotEmpty == true
          ? controller.posUpload.value!.name
          : controller.name.isNotEmpty
          ? controller.name
          : 'POS Upload';
      final isLoading = controller.isLoading.value;
      final posUpload = controller.posUpload.value;
      final hasDeliveryActions = controller.deliveryActions.isNotEmpty;
      // Gate on the loaded DN object (not linkedDocName): if the DN detail
      // fetch failed, deliveryNote stays null and the export stays disabled
      // instead of throwing when the sheet opens.
      final canShare =
          controller.deliveryNote.value != null ||
          controller.packingSlips.isNotEmpty;

      return DefaultTabController(
        length: 2,
        child: Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (ctx, _) => [
              DocTypeFormHeader(
                title: title,
                docType: 'POS Upload',
                statusLabel: posUpload?.status,
                onShare: canShare
                    ? () => showPosUploadExportSheet(context, controller)
                    : null,
                extraActions: [
                  Obx(() {
                    if (!controller.deliveryActionDiscoveryFailed.value) {
                      return const SizedBox.shrink();
                    }
                    return AsyncIconButton(
                      busy: controller.deliveryActionBusy,
                      showSpinnerWhenBusy: () =>
                          controller.isRetryingDeliveryActions,
                      onPressed: controller.retryDeliveryActions,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Retry delivery actions',
                    );
                  }),
                  Obx(
                    () => DocumentPrintButton(
                      doctype: 'POS Upload',
                      name: controller.posUpload.value?.name,
                      isDirty: controller.isDirty,
                    ),
                  ),
                  RealtimeSyncStatusIcon(
                    isConnected: controller.isRealtimeConnected,
                    isSyncing: controller.isRemoteSyncing,
                  ),
                  ReportFieldsAction(
                    controller: controller.itemFields,
                    layout: controller.itemLayout,
                  ),
                ],
                bottom: hasDeliveryActions
                    ? PreferredSize(
                        preferredSize: Size.fromHeight(
                          _tabs.preferredSize.height + _deliveryActionsHeight,
                        ),
                        child: Column(
                          children: [_buildDeliveryActions(context), _tabs],
                        ),
                      )
                    : _tabs,
              ),
            ],
            body: isLoading
                ? const Center(child: CircularProgressIndicator())
                : posUpload == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'POS Upload not found.',
                          style: TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  )
                : TabBarView(
                    children: [
                      PosUploadDetailsTab(controller: controller),
                      PosUploadItemsTab(controller: controller),
                    ],
                  ),
          ),
        ),
      );
    });
  }

  Widget _buildDeliveryActions(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final route = ModalRoute.of(context);
    final style = FilledButton.styleFrom(
      backgroundColor: colors.onPrimary,
      foregroundColor: colors.primary,
      disabledBackgroundColor: colors.primary,
      disabledForegroundColor: colors.onPrimary,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    );
    return SizedBox(
      height: _deliveryActionsHeight,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Obx(
            () => Row(
              children: [
                for (final action in controller.deliveryActions)
                  Padding(
                    key: ValueKey(action),
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: AsyncFilledButton(
                      busy: controller.deliveryActionBusy,
                      showSpinnerWhenBusy: () =>
                          controller.isApplyingDeliveryAction(action),
                      label: action.label,
                      icon: Icon(workflowActionIcon(action.icon), size: 18),
                      style: style,
                      spinnerColor: colors.onPrimary,
                      onPressed: () => controller.runDeliveryAction(
                        action,
                        (options) => showWorkflowActionSheet(
                          context,
                          action,
                          options: options,
                        ),
                        isFormCurrent: () =>
                            context.mounted && (route?.isCurrent ?? true),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
