import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';

/// One task with a tick box. Tapping the rest opens it.
class CrmTaskTile extends StatelessWidget {
  const CrmTaskTile({
    super.key,
    required this.task,
    required this.onTap,
    required this.onToggle,
    this.busy = false,
    this.detail = '',
  });

  final CrmTask task;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final bool busy;

  /// An extra line, such as the record or the person.
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final due = task.dueDate;
    final late =
        !task.isClosed && bucketOf(task, DateTime.now()) == TaskBucket.overdue;
    final lateInk = theme.brightness == Brightness.dark
        ? AppColors.red300
        : AppColors.red700;
    final small = theme.textTheme.bodySmall;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: task.isClosed ? 'Mark as not done' : 'Mark as done',
                onPressed: busy ? null : onToggle,
                icon: busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        task.isClosed
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                      ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        decoration: task.isClosed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (due != null)
                      Text(
                        crmTimeLabel(due, dateOnly: task.allDay),
                        style: small?.copyWith(color: late ? lateInk : muted),
                      ),
                    if (detail.isNotEmpty || task.priority == 'High')
                      Text(
                        [
                          if (task.priority == 'High') 'High priority',
                          if (detail.isNotEmpty) detail,
                        ].join(' · '),
                        style: small?.copyWith(color: muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
