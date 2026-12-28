import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/crm_edit_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';

/// The page around every CRM form: header, Save, Edit, loading, failure and
/// the question before unsaved text is dropped.
class CrmEditScaffold<T> extends StatelessWidget {
  const CrmEditScaffold({
    super.key,
    required this.controller,
    required this.details,
    this.detailsKey,
    this.tabs,
    this.page,
    this.pageTitle,
    this.dock,
    this.menu,
  });

  final CrmEditController<T> controller;

  /// The cards of the form; the record is null while a new one is written.
  final List<Widget> Function(BuildContext context, T? record) details;

  /// Another key starts the cards at their top again.
  final Key? Function()? detailsKey;

  /// The tabs beside Details, which a saved record has.
  final List<(String, Widget)>? Function(T record)? tabs;

  /// Shown in place of the cards and tabs, unless it answers null.
  final Widget? Function(T record)? page;

  /// The title over [page]; the record's own then moves above it.
  final String? Function()? pageTitle;

  /// Docked at the bottom. It then holds Save, not the header.
  final Widget? Function(T? record)? dock;

  /// The last button of the header.
  final Widget Function(T record)? menu;

  @override
  Widget build(BuildContext context) {
    controller.page = ModalRoute.of(context);
    return Obx(() => _page(context));
  }

  Widget _page(BuildContext context) {
    // Read here, not in headerSliverBuilder: that runs after this builder
    // has returned, so Obx would not notice a change.
    final record = controller.record.value;
    final isNew = controller.isNew;
    final isDirty = controller.isDirty.value;
    final canLeave = controller.canLeave;
    final isSaving = controller.isSaving.value;
    final saveResult = controller.saveResult.value;
    final canEdit = controller.canEdit;
    final editable = controller.isEditable;
    final loading = controller.isLoading.value;
    final error = controller.loadError.value;
    // Built here for the same reason.
    final sections = loading || (!isNew && record == null)
        ? const <Widget>[]
        : details(context, record);
    final page = record == null || loading ? null : this.page?.call(record);
    final pageTitle = page == null ? null : this.pageTitle?.call();
    final others = record == null || page != null ? null : tabs?.call(record);
    final dock = loading || (!isNew && record == null)
        ? null
        : this.dock?.call(record);
    final hasTabs = others != null;

    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.goBack();
      },
      child: DefaultTabController(
        // A new record gains its tabs once it is saved.
        key: ValueKey(hasTabs),
        length: 1 + (others?.length ?? 0),
        child: Scaffold(
          bottomNavigationBar: dock,
          body: NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
                sliver: DocTypeFormHeader(
                  title: isNew
                      ? 'New ${controller.noun}'
                      : record == null
                      ? controller.name
                      : pageTitle ?? controller.titleOf(record),
                  docType: record != null && pageTitle != null
                      ? controller.titleOf(record)
                      : controller.doctype,
                  statusLabel: record == null
                      ? null
                      : controller.statusOf(record),
                  canSave: isDirty,
                  isSaving: isSaving,
                  saveResult: saveResult,
                  onSave: editable && this.dock == null ? controller.save : null,
                  onReload: isNew ? null : controller.reloadDocument,
                  bottom: !hasTabs
                      ? null
                      : TabBar(
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          tabs: [
                            const Tab(text: 'Details'),
                            for (final tab in others) Tab(text: tab.$1),
                          ],
                        ),
                  extraActions: [
                    if (canEdit)
                      DocTypeGuard(
                        doctype: controller.doctype,
                        permType: 'write',
                        child: Builder(
                          builder: (context) => IconButton(
                            tooltip: 'Edit',
                            onPressed: () {
                              controller.edit();
                              // The fields are on Details.
                              DefaultTabController.of(context).animateTo(0);
                            },
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ),
                      ),
                    if (record != null && menu != null) menu!(record),
                  ],
                ),
              ),
            ],
            body: loading
                ? const Center(child: CircularProgressIndicator())
                : !isNew && record == null
                ? Center(
                    child: FormEmptyState(
                      icon: Icons.cloud_off_outlined,
                      message:
                          error ?? 'This ${controller.noun} no longer exists',
                      action: OutlinedButton(
                        onPressed: controller.load,
                        child: const Text('Retry'),
                      ),
                    ),
                  )
                : page ??
                    TabBarView(
                    children: [
                      CrmFormTab(key: detailsKey?.call(), children: sections),
                      if (others != null)
                        for (final tab in others) tab.$2,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
