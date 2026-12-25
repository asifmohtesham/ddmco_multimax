import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/task/crm_task_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_task_tile.dart';
import 'package:multimax/app/modules/global_widgets/app_shell_scaffold.dart';
import 'package:multimax/app/modules/global_widgets/doc_card_skeleton.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/doctype_list_header.dart';
import 'package:multimax/app/modules/global_widgets/list_empty_state.dart';

class CrmTaskScreen extends StatefulWidget {
  const CrmTaskScreen({super.key});

  @override
  State<CrmTaskScreen> createState() => _CrmTaskScreenState();
}

class _CrmTaskScreenState extends State<CrmTaskScreen> {
  final controller = Get.find<CrmTaskController>();
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppShellScaffold(
      floatingActionButtonHeaderKey: _headerKey,
      floatingActionButton: DocTypeGuard(
        doctype: CrmProvider.task,
        permType: 'create',
        child: FloatingActionButton.extended(
          onPressed: controller.open,
          tooltip: 'New task',
          icon: const Icon(Icons.add),
          label: const Text('New task'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: controller.load,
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
                title: 'Follow-up Task',
                automaticallyImplyLeading: false,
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
    final buckets = controller.buckets;
    if (buckets.isEmpty) {
      if (controller.isLoading.value) {
        return const SliverToBoxAdapter(child: DocCardSkeletonList());
      }
      final error = controller.loadError.value;
      return SliverFillRemaining(
        hasScrollBody: false,
        child: ListEmptyState(
          hasActiveFilters: false,
          emptyIcon: error == null ? Icons.task_alt : Icons.cloud_off_outlined,
          emptyTitle: error == null
              ? 'Nothing to follow up'
              : 'Could not load your tasks',
          emptyMessage: error ?? 'Open tasks assigned to you appear here.',
          filteredTitle: '',
          filteredMessage: '',
          onClearFilters: () {},
          onReload: controller.load,
        ),
      );
    }
    final heading = Theme.of(context).textTheme.titleSmall;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      sliver: SliverList.list(
        children: [
          for (final (bucket, tasks) in buckets) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Semantics(
                header: true,
                child: Text(
                  '${bucket.label} (${tasks.length})',
                  style: heading,
                ),
              ),
            ),
            for (final task in tasks)
              CrmTaskTile(
                key: ValueKey(task.name),
                task: task,
                detail: controller.customerOf(task),
                onTap: () => controller.open(task),
                onToggle: () => controller.setDone(task, true),
              ),
          ],
          const CrmEndOfList(),
        ],
      ),
    );
  }
}
