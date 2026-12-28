import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_tasks_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_when_picker.dart';

/// The earliest open task of a lead, with what is usually done to it.
class CrmNextFollowUpCard extends StatelessWidget {
  const CrmNextFollowUpCard({
    super.key,
    required this.timeline,
    required this.title,
    required this.me,
    required this.ownerLabel,
  });

  final CrmTimelineController timeline;

  /// The name of a new follow-up.
  final String title;
  final String me;
  final String Function(String user) ownerLabel;

  @override
  Widget build(BuildContext context) => Obx(() {
    final task = openTasks(timeline.timeline.value.tasks).firstOrNull;
    return task == null ? _none(context) : _card(context, task);
  });

  Widget _none(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            'No follow-up set',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          OutlinedButton.icon(
            onPressed: () => showCrmFollowUpSheet(timeline, title: title, me: me),
            icon: const Icon(Icons.add),
            label: const Text('Set follow-up'),
          ),
        ],
      ),
    ),
  );

  Widget _card(BuildContext context, CrmTask task) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    final now = DateTime.now();
    final due = task.dueDate;
    final late = bucketOf(task, now) == TaskBucket.overdue;
    final isDark = theme.brightness == Brightness.dark;
    final ink = late
        ? (isDark ? AppColors.red300 : AppColors.red700)
        : scheme.textMuted;
    final busy =
        timeline.tickingTasks.contains(task.name) ||
        timeline.isSavingFollowUp.value;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      color: late
          ? Color.alphaBlend(
              AppColors.red500.withValues(alpha: 0.13),
              scheme.fg,
            )
          : null,
      child: InkWell(
        onTap: () => openCrmTask(timeline, task),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    late ? Icons.alarm : Icons.event_outlined,
                    size: 18,
                    color: ink,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      late ? 'Follow-up overdue' : 'Next follow-up',
                      style: theme.textTheme.labelLarge?.copyWith(color: ink),
                    ),
                  ),
                  if (late && due != null)
                    Text(
                      crmLateLabel(due, now),
                      style: theme.textTheme.labelLarge?.copyWith(color: ink),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(task.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                [
                  if (due != null)
                    crmDueLabel(due, now, dateOnly: task.allDay)
                  else
                    'No date',
                  if (task.assignedTo.isNotEmpty) ownerLabel(task.assignedTo),
                  if (task.priority == 'High') 'High priority',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: ink),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : () => _done(task),
                      icon: timeline.tickingTasks.contains(task.name)
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: const Text('Done'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => showCrmFollowUpSheet(
                              timeline,
                              title: title,
                              me: me,
                              task: task,
                            ),
                      icon: const Icon(Icons.edit_calendar_outlined),
                      label: const Text('Move'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _done(CrmTask task) async {
    final error = await timeline.tickTask(task, true);
    if (error != null) {
      AppNotification.error(error);
      return;
    }
    AppNotification.withAction(
      'Follow-up finished',
      label: 'Undo',
      onPressed: () => timeline.setTaskDone(task, false),
    );
  }
}

/// Asks for a time and saves it: moves [task], or makes a new follow-up called
/// [title] for [me].
Future<void> showCrmFollowUpSheet(
  CrmTimelineController timeline, {
  required String title,
  required String me,
  CrmTask? task,
}) => Get.bottomSheet(
  SheetStatusBarGap(
    child: _FollowUpSheet(
      timeline: timeline,
      title: title,
      me: me,
      task: task,
    ),
  ),
  isScrollControlled: true,
);

class _FollowUpSheet extends StatefulWidget {
  const _FollowUpSheet({
    required this.timeline,
    required this.title,
    required this.me,
    this.task,
  });

  final CrmTimelineController timeline;
  final String title;
  final String me;
  final CrmTask? task;

  @override
  State<_FollowUpSheet> createState() => _FollowUpSheetState();
}

class _FollowUpSheetState extends State<_FollowUpSheet> {
  DateTime? _due;
  String? _error;

  Future<void> _save(DateTime due) async {
    setState(() {
      _due = due;
      _error = null;
    });
    final task = widget.task;
    final error = task == null
        ? await widget.timeline.addFollowUp(
            title: widget.title,
            due: due,
            assignedTo: widget.me,
          )
        : await widget.timeline.moveTask(task, due);
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop();
    AppNotification.success(
      'Follow-up set for ${crmDueLabel(due, DateTime.now())}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Obx(() {
            final busy = widget.timeline.isSavingFollowUp.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.task == null ? 'Follow up when?' : 'Move to when?',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.task?.title ?? widget.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.scheme.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                // Keeps its height, so that nothing jumps while saving.
                SizedBox(
                  height: 4,
                  child: busy ? const LinearProgressIndicator() : null,
                ),
                const SizedBox(height: 8),
                CrmWhenPicker(value: _due, enabled: !busy, onChanged: _save),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          openCrmTask(widget.timeline, widget.task);
                        },
                  icon: const Icon(Icons.open_in_new),
                  label: Text(
                    widget.task == null ? 'All task fields' : 'Open the task',
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
