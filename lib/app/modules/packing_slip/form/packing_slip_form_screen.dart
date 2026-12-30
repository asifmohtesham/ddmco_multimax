import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_case_and_rest.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_checklist.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dn_link_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dock.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_more_menu.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_note_state.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_other_slips_banner.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_tabs.dart';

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
    // case and stays where it is, unless it shows only the open case.
    _caseWorker = ever(controller.switchingTo, (slip) {
      if (slip == null &&
          _scroll.hasClients &&
          (controller.layout.value == PackingSlipLayout.caseAndRest ||
              controller.shownFilter == PackingSlipFormController.thisCase)) {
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
      child: layout == PackingSlipLayout.tabs
          ? const PackingSlipTabs()
          : Scaffold(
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
                        const PackingSlipMoreMenu(),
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
                          PackingSlipLayout.caseAndRest =>
                            const PackingSlipCaseBar(),
                          _ => const PackingSlipCaseStrip(),
                        },
                      ),
                      SliverPadding(
                        padding: sideInsets(context),
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            const SliverToBoxAdapter(
                              child: PackingSlipOtherSlipsBanner(),
                            ),
                            const SliverToBoxAdapter(
                              child: PackingSlipDnLinkBanner(),
                            ),
                            switch (layout) {
                              PackingSlipLayout.caseAndRest =>
                                const PackingSlipCaseAndRest(),
                              _ => const PackingSlipChecklist(),
                            },
                            const SliverToBoxAdapter(
                              child: PackingSlipNoteState(),
                            ),
                            const SliverToBoxAdapter(
                              child: ListEndFooter(
                                hasMore: false,
                                label: 'End of list',
                              ),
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
