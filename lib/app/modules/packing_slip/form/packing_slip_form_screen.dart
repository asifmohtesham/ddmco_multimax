import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_sheet.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_case_strip.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_combined.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_dock.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_more_menu.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_nested.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_note_state.dart';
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
    // Another case starts at its top.
    _caseWorker = ever(controller.casesEntered, (_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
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
                        ReportFieldsAction(
                          controller: controller.rowFields,
                          layout: controller.rowLayout,
                          preview: packingSlipFieldsPreview,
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
                      const PinnedHeaderSliver(child: PackingSlipCaseStrip()),
                      SliverPadding(
                        padding: sideInsets(context),
                        sliver: SliverMainAxisGroup(
                          slivers: const [
                            PackingSlipCombined(),
                            SliverToBoxAdapter(
                              child: PackingSlipNoteState(),
                            ),
                            SliverToBoxAdapter(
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
