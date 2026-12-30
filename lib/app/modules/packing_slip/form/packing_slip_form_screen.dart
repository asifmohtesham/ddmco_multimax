import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_case_and_rest.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_checklist.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_details_sheet.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dn_link_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dock.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_other_slips_banner.dart';

/// The cases of a Delivery Note, one Packing Slip at a time, in the layout the
/// user picked ([PackingSlipLayout]).
class PackingSlipFormScreen extends StatefulWidget {
  const PackingSlipFormScreen({super.key});

  @override
  State<PackingSlipFormScreen> createState() => _PackingSlipFormScreenState();
}

class _PackingSlipFormScreenState extends State<PackingSlipFormScreen> {
  final controller = Get.find<PackingSlipFormController>();
  final _scroll = ScrollController();
  late final Worker _caseWorker;

  @override
  void initState() {
    super.initState();
    // Another case starts at its top. The checklist is the same list for every
    // case and stays where it is.
    _caseWorker = ever(controller.switchingTo, (slip) {
      if (slip == null &&
          _scroll.hasClients &&
          controller.layout.value == PackingSlipLayout.caseAndRest) {
        _scroll.jumpTo(0);
      }
    });
  }

  @override
  void dispose() {
    _caseWorker.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final slip = controller.packingSlip.value;
    final isDirty = controller.isDirty.value;
    final isLoading = controller.isLoading.value;
    final layout = controller.layout.value;

    return PopScope(
      canPop: !(isDirty && controller.hasUnsavedRows),
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await controller.confirmDiscard();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        bottomNavigationBar: slip == null || isLoading
            ? null
            : const PackingSlipDock(),
        body: Scrollbar(
          controller: _scroll,
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              DocTypeFormHeader(
                title: slip?.name ?? 'Packing Slip',
                statusLabel: slip?.status,
                docStatus: slip?.docstatus ?? 0,
                compact: true,
                avoidSideInsets: true,
                // Save is in the dock, in reach of the thumb.
                canSave: false,
                onSave: null,
                onReload: controller.mode != 'new' && !isDirty
                    ? controller.reloadDocument
                    : null,
                extraActions: [
                  RealtimeSyncStatusIcon(
                    isConnected: controller.isRealtimeConnected,
                    isSyncing: controller.isRemoteSyncing,
                  ),
                  const _MoreMenu(),
                ],
              ),
              if (isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (slip == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: FormEmptyState(
                    icon: Icons.error_outline,
                    message: 'This Packing Slip could not be opened.',
                    action: FilledButton.icon(
                      onPressed: controller.fetchDocument,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Retry'),
                    ),
                  ),
                )
              else ...[
                PinnedHeaderSliver(
                  child: switch (layout) {
                    PackingSlipLayout.caseAndRest => const PackingSlipCaseBar(),
                    PackingSlipLayout.checklist =>
                      const PackingSlipCaseStrip(),
                  },
                ),
                SliverPadding(
                  padding: sideInsets(context),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      const SliverToBoxAdapter(child: PackingSlipOtherSlipsBanner()),
                      const SliverToBoxAdapter(child: PackingSlipDnLinkBanner()),
                      switch (layout) {
                        PackingSlipLayout.caseAndRest => const PackingSlipCaseAndRest(),
                        PackingSlipLayout.checklist => const PackingSlipChecklist(),
                      },
                      const SliverToBoxAdapter(child: _NoteState()),
                      const SliverToBoxAdapter(
                        child: ListEndFooter(hasMore: false, label: 'End of list'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  });
}

/// Shown until the Delivery Note is there; without it nothing can be packed.
class _NoteState extends GetView<PackingSlipFormController> {
  const _NoteState();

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
      message: 'The Delivery Note could not be read, so what is still to pack '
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

class _MoreMenu extends StatelessWidget {
  const _MoreMenu();

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: 'More',
    icon: const Icon(Icons.more_vert),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      _item(Icons.info_outline, 'Details', showPackingSlipDetails),
      _item(
        Icons.dashboard_customize_outlined,
        'Change layout',
        choosePackingSlipLayout,
      ),
    ],
  );

  static PopupMenuItem<VoidCallback> _item(
    IconData icon,
    String label,
    VoidCallback action,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: AppSpace.s3),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
