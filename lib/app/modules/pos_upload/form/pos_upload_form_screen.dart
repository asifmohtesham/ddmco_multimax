import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/document_print_button.dart';
import 'package:multimax/app/modules/global_widgets/pinned_overlay_sliver.dart';
import 'package:multimax/app/modules/global_widgets/realtime_sync_status_icon.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_sheet.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_line_detail.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_details_tab.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_export_sheet.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_form_parts.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_items_tab.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_packing_tab.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_stage_track.dart';

/// Stage track: where the order is, its next step, then Items, Packing and
/// Details. See `docs/pos_upload_form.md`.
class PosUploadFormScreen extends GetView<PosUploadFormController> {
  const PosUploadFormScreen({super.key});

  @override
  Widget build(BuildContext context) => _PosUploadForm(controller: controller);
}

enum _FormTab { items, packing, details }

class _PosUploadForm extends StatefulWidget {
  const _PosUploadForm({required this.controller});

  final PosUploadFormController controller;

  @override
  State<_PosUploadForm> createState() => _PosUploadFormState();
}

class _PosUploadFormState extends State<_PosUploadForm>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _pinned = ValueNotifier(PosUploadPinned.none);

  /// How far the page scrolls until the tabs stop under the pinned bar. The
  /// card is gone at the same moment.
  final _tabsPinnedAt = ValueNotifier<double>(0);
  double _trackHeight = 0;
  double _cardHeight = 0;

  late final Worker _noticeWorker;
  late final TabController _tabController;

  /// Packing needs a Delivery Note.
  late final List<_FormTab> _tabs = [
    _FormTab.items,
    if (OrderProgress.usesDeliveryNote(_ctrl.name)) _FormTab.packing,
    _FormTab.details,
  ];
  _FormTab _tab = _FormTab.items;

  PosUploadFormController get _ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this)
      ..addListener(_onTab);
    _scroll.addListener(_updatePinned);
    // A refusal is explained at the top; an action taken from the pinned bar
    // must not fail unseen.
    _noticeWorker = ever(_ctrl.deliveryActionNotice, (String? notice) {
      if (notice == null || !_scroll.hasClients || _scroll.offset == 0) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _noticeWorker.dispose();
    _tabController.dispose();
    _scroll.dispose();
    _pinned.dispose();
    _tabsPinnedAt.dispose();
    super.dispose();
  }

  void _onTab() {
    final tab = _tabs[_tabController.index];
    if (tab == _tab) return;
    // A tab opens at its top: under the pinned tabs, or where the page is.
    if (_scroll.hasClients && _scroll.offset > _tabsPinnedAt.value) {
      _scroll.jumpTo(_tabsPinnedAt.value);
    }
    FocusScope.of(context).unfocus();
    setState(() => _tab = tab);
  }

  void _show(_FormTab tab) => _tabController.animateTo(_tabs.indexOf(tab));

  void _updatePinned() {
    if (!mounted) return;
    const shrink =
        DocTypeFormHeader.expandedHeight - DocTypeFormHeader.collapsedHeight;
    final trackGone = shrink + _trackHeight;
    _tabsPinnedAt.value = math.max(
      0,
      trackGone + _cardHeight - PosUploadPinnedBar.height,
    );
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    _pinned.value = _cardHeight == 0
        ? PosUploadPinned.none
        : offset >= _tabsPinnedAt.value
        ? PosUploadPinned.action
        : offset >= trackGone
        ? PosUploadPinned.track
        : PosUploadPinned.none;
  }

  void _onSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 300) return;
    final next = _tabController.index + (velocity < 0 ? 1 : -1);
    if (next >= 0 && next < _tabs.length) _tabController.animateTo(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Obx(() {
        final upload = _ctrl.posUpload.value;
        final loading = _ctrl.isLoading.value;
        final shown = !loading && upload != null;
        return RefreshIndicator(
          onRefresh: _ctrl.reloadDocument,
          edgeOffset:
              MediaQuery.paddingOf(context).top +
              DocTypeFormHeader.expandedHeight,
          child: Scrollbar(
            controller: _scroll,
            child: GestureDetector(
              onHorizontalDragEnd: shown ? _onSwipe : null,
              child: CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  _header(context),
                  if (loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (upload == null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: PosUploadEmptyState(
                        icon: Icons.cloud_off_outlined,
                        title: 'POS Upload not found.',
                        subtitle:
                            'Check the connection, or that it still exists.',
                        actionLabel: 'Try again',
                        onAction: _ctrl.retryLoad,
                      ),
                    )
                  else
                    ..._body(context),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _header(BuildContext context) {
    final upload = _ctrl.posUpload.value;
    final name = upload != null && upload.name.isNotEmpty
        ? upload.name
        : _ctrl.name;
    // Gate on the loaded DN object (not linkedDocName): if the DN detail
    // fetch failed, deliveryNote stays null and the export stays disabled
    // instead of throwing when the sheet opens.
    final canShare =
        _ctrl.deliveryNote.value != null || _ctrl.packingSlips.isNotEmpty;
    // The status is on the track, or in the pinned bar.
    return DocTypeFormHeader(
      title: name.isEmpty ? 'POS Upload' : name,
      docType: 'POS Upload',
      avoidSideInsets: true,
      onShare: canShare ? () => showPosUploadExportSheet(context, _ctrl) : null,
      extraActions: [
        Obx(
          () => DocumentPrintButton(
            doctype: 'POS Upload',
            name: _ctrl.posUpload.value?.name,
            isDirty: _ctrl.isDirty,
          ),
        ),
        RealtimeSyncStatusIcon(
          isConnected: _ctrl.isRealtimeConnected,
          isSyncing: _ctrl.isRemoteSyncing,
        ),
        ReportFieldsAction(
          controller: _ctrl.itemFields,
          layout: _ctrl.itemLayout,
          preview: posUploadFieldsPreview,
        ),
      ],
    );
  }

  List<Widget> _body(BuildContext context) => [
    PinnedOverlaySliver(
      height: PosUploadPinnedBar.height,
      child: ValueListenableBuilder(
        valueListenable: _pinned,
        builder: (context, pinned, _) =>
            PosUploadPinnedBar(controller: _ctrl, pinned: pinned),
      ),
    ),
    SliverToBoxAdapter(
      child: HeightReporter(
        onHeight: (height) {
          _trackHeight = height;
          _updatePinned();
        },
        child: PosUploadStageTrack(controller: _ctrl),
      ),
    ),
    SliverToBoxAdapter(
      child: HeightReporter(
        onHeight: (height) {
          _cardHeight = height;
          _updatePinned();
        },
        child: Padding(
          padding: sideInsets(context),
          child: PosUploadNextStepCard(
            controller: _ctrl,
            onChangeStatus: () => _show(_FormTab.details),
          ),
        ),
      ),
    ),
    SliverPersistentHeader(
      pinned: true,
      delegate: _TabsDelegate(
        controller: _tabController,
        labels: [
          for (final tab in _tabs)
            switch (tab) {
              _FormTab.items => 'Items ${_ctrl.posUpload.value!.items.length}',
              _FormTab.packing => 'Packing',
              _FormTab.details => 'Details',
            },
        ],
        color: context.scheme.bg,
        insets: sideInsets(context),
      ),
    ),
    SliverPadding(
      padding: sideInsets(context),
      sliver: switch (_tab) {
        _FormTab.items => PosUploadItemsTab(controller: _ctrl),
        _FormTab.packing => PosUploadPackingTab(
          controller: _ctrl,
          onCase: (option) {
            _ctrl.filterByCase(option);
            _show(_FormTab.items);
          },
        ),
        _FormTab.details => SliverToBoxAdapter(
          child: PosUploadDetailsTab(controller: _ctrl),
        ),
      },
    ),
    // Room for the tabs to stay pinned over a short tab: a search that leaves
    // one line must not throw the page back to the top.
    ValueListenableBuilder(
      valueListenable: _tabsPinnedAt,
      builder: (context, pinnedAt, _) => SliverLayoutBuilder(
        builder: (context, box) => SliverToBoxAdapter(
          child: SizedBox(
            height: math.max(
              0,
              pinnedAt + box.viewportMainAxisExtent - box.precedingScrollExtent,
            ),
          ),
        ),
      ),
    ),
  ];
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  const _TabsDelegate({
    required this.controller,
    required this.labels,
    required this.color,
    required this.insets,
  });

  final TabController controller;
  final List<String> labels;
  final Color color;
  final EdgeInsets insets;

  @override
  double get minExtent => kTextTabBarHeight;
  @override
  double get maxExtent => kTextTabBarHeight;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      Material(
        color: color,
        child: Padding(
          padding: insets,
          child: TabBar(
            controller: controller,
            tabs: [for (final label in labels) Tab(text: label)],
          ),
        ),
      );

  @override
  bool shouldRebuild(_TabsDelegate old) =>
      controller != old.controller ||
      color != old.color ||
      insets != old.insets ||
      !listEquals(labels, old.labels);
}
