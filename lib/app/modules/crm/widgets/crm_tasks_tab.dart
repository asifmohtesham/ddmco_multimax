import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_open.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_task_tile.dart';
import 'package:multimax/app/modules/crm/widgets/crm_timeline_tab.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';

/// Everyone's tasks on one lead or deal, open ones first.
class CrmTasksTab extends StatelessWidget {
  const CrmTasksTab({
    super.key,
    required this.timeline,
    required this.ownerLabel,
  });

  final CrmTimelineController timeline;
  final String Function(String user) ownerLabel;

  @override
  Widget build(BuildContext context) => CrmTimelineTab(
    timeline: timeline,
    builder: (context, data) => [
      FilledButton.icon(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: const Text('Add task'),
      ),
      const SizedBox(height: 12),
      if (data.tasks.isEmpty)
        const FormEmptyState(icon: Icons.task_alt, message: 'No tasks yet.')
      else ...[
        for (final task in data.tasks.where((t) => !t.isClosed)) _tile(task),
        for (final task in data.tasks.where((t) => t.isClosed)) _tile(task),
        const CrmEndOfList(),
      ],
    ],
  );

  Widget _tile(CrmTask task) => Obx(
    () => CrmTaskTile(
      key: ValueKey(task.name),
      task: task,
      busy: timeline.tickingTasks.contains(task.name),
      detail: task.assignedTo.isEmpty ? '' : ownerLabel(task.assignedTo),
      onTap: () => _open(task),
      onToggle: () => timeline.setTaskDone(task, !task.isClosed),
    ),
  );

  Future<void> _open([CrmTask? task]) async {
    if (!await closeCrmForm(AppRoutes.CRM_TASK_FORM)) return;
    await Get.toNamed(
      AppRoutes.CRM_TASK_FORM,
      arguments: {
        'name': task?.name ?? '',
        'mode': task == null ? 'new' : 'view',
        'reference_doctype': timeline.doctype,
        'reference_docname': timeline.name,
        'from_record': true,
      },
    );
    await timeline.refreshIfOpened();
  }
}
