import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/crm_list_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/app_shell_scaffold.dart';
import 'package:multimax/app/modules/global_widgets/doc_card_skeleton.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/doctype_list_header.dart';
import 'package:multimax/app/modules/global_widgets/filter_chip_widget.dart';
import 'package:multimax/app/modules/global_widgets/header_choice_row.dart';
import 'package:multimax/app/modules/global_widgets/list_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/option_picker_sheet.dart';
import 'package:multimax/app/modules/global_widgets/result_count_pill.dart';

/// The list screen shared by leads and deals. Tapping a card opens its form.
class CrmListScreen<T> extends StatefulWidget {
  const CrmListScreen({
    super.key,
    required this.controller,
    required this.title,
    required this.noun,
    required this.icon,
    required this.cardBuilder,
    this.extraChoices,
  });

  final CrmListController<T> controller;

  /// Singular, as on every list screen.
  final String title;

  /// Lower case and singular; `s` makes the plural.
  final String noun;
  final IconData icon;
  final Widget Function(BuildContext context, T row) cardBuilder;

  /// Chips shown before the stages.
  final List<HeaderChoiceOption> Function()? extraChoices;

  @override
  State<CrmListScreen<T>> createState() => _CrmListScreenState<T>();
}

class _CrmListScreenState<T> extends State<CrmListScreen<T>> {
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();

  CrmListController<T> get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.offset >= _scroll.position.maxScrollExtent * 0.9) {
      controller.fetch(isLoadMore: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppShellScaffold(
      floatingActionButtonHeaderKey: _headerKey,
      floatingActionButton: DocTypeGuard(
        doctype: controller.doctype,
        permType: 'create',
        child: FloatingActionButton.extended(
          onPressed: controller.openNew,
          tooltip: 'New ${widget.noun}',
          icon: const Icon(Icons.add),
          label: Text('New ${widget.noun}'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.fetch(clear: true),
        color: colors.primary,
        backgroundColor: colors.surfaceContainerHighest,
        child: Scrollbar(
          controller: _scroll,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              DocTypeListHeader(
                sliverKey: _headerKey,
                title: widget.title,
                automaticallyImplyLeading: false,
                searchDoctype: controller.doctype,
                searchRoute: controller.formRoute,
                searcher: controller.suggest,
                searchQuery: controller.searchQuery,
                onSearchChanged: controller.onSearchChanged,
                onSearchClear: controller.clearSearch,
                extraActions: [
                  IconButton(
                    tooltip: 'Sort',
                    icon: const Icon(Icons.sort),
                    onPressed: () => showOptionPickerSheet(
                      context,
                      title: 'Sort by',
                      options: controller.sortOptions.keys.toList(),
                      selected: controller.sort.value,
                      onSelected: controller.setSort,
                    ),
                  ),
                ],
                filterChipsBuilder: (context) => [
                  if (controller.searchQuery.value.trim().isNotEmpty)
                    FilterChipWidget(
                      icon: Icons.search,
                      label: 'Search: ${controller.searchQuery.value.trim()}',
                      onDeleted: controller.clearSearch,
                    ),
                ],
                measuredBottomBuilder: (_) => _stageChips(),
              ),
              SliverToBoxAdapter(
                child: Obx(() {
                  if (controller.rows.isEmpty) return const SizedBox.shrink();
                  return ResultCountPill(
                    count: controller.rows.length,
                    hasMore: controller.hasMore.value,
                    hasActiveFilters: controller.isFiltered,
                    noun: widget.noun,
                    icon: widget.icon,
                  );
                }),
              ),
              Obx(() => _content(context)),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + 80,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final rows = controller.rows;
    if (rows.isEmpty) {
      if (controller.isLoading.value) {
        return const SliverToBoxAdapter(child: DocCardSkeletonList());
      }
      final error = controller.loadError.value;
      return SliverFillRemaining(
        hasScrollBody: false,
        child: ListEmptyState(
          hasActiveFilters: error == null && controller.isFiltered,
          emptyIcon: error == null ? widget.icon : Icons.cloud_off_outlined,
          emptyTitle: error == null
              ? 'No ${widget.noun}s yet'
              : 'Could not load ${widget.noun}s',
          emptyMessage: error ?? 'Pull to refresh or create a new one.',
          filteredTitle: 'No matching ${widget.noun}s',
          filteredMessage: 'Try another search or stage.',
          onClearFilters: controller.clearFilters,
          onReload: () => controller.fetch(clear: true),
        ),
      );
    }
    // Read here: the cards are built after this Obx has finished listening.
    controller.stages.length;
    controller.userNames.length;
    final hasMore = controller.hasMore.value;
    return SliverList.builder(
      itemCount: rows.length + 1,
      itemBuilder: (context, index) => index == rows.length
          ? ListEndFooter(hasMore: hasMore, label: 'End of list')
          : widget.cardBuilder(context, rows[index]),
    );
  }

  HeaderChoiceRow _stageChips() {
    final selected = controller.activeFilters['status'];
    final busy = controller.isLoading.value;
    return HeaderChoiceRow(
      busy: busy,
      busyLabel: busy ? 'Loading ${widget.noun}s' : null,
      options: [
        ...?widget.extraChoices?.call(),
        for (final stage in controller.stages)
          HeaderChoiceOption(
            id: 'stage:${stage.name}',
            groupId: 'stage',
            label: stage.name,
            semanticLabel: 'Stage, ${stage.name}',
            selected: selected == stage.name,
            selectedHint: 'Activate to clear the stage filter',
            dotColor: crmStageRamp(stage.color).$1,
            onPressed: () => controller.toggleStage(stage.name),
          ),
      ],
    );
  }
}
