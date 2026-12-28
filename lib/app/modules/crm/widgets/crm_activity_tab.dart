import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:multimax/app/data/models/crm_activity.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_timeline_tab.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';

/// What happened to a lead or deal, newest first.
class CrmActivityTab extends StatelessWidget {
  const CrmActivityTab({
    super.key,
    required this.timeline,
    required this.ownerLabel,
  });

  final CrmTimelineController timeline;
  final String Function(String user) ownerLabel;

  @override
  Widget build(BuildContext context) => CrmTimelineTab(
    timeline: timeline,
    builder: (context, data) => data.activities.isEmpty
        ? const [
            FormEmptyState(
              icon: Icons.history,
              message: 'Nothing has happened here yet.',
            ),
          ]
        : [
            for (final activity in data.activities)
              CrmActivityRow(activity: activity, ownerLabel: ownerLabel),
            const CrmEndOfList(),
          ],
  );

}

/// One line of the history.
class CrmActivityRow extends StatelessWidget {
  const CrmActivityRow({
    super.key,
    required this.activity,
    required this.ownerLabel,
    this.timeOnly = false,
  });

  final CrmActivity activity;
  final String Function(String user) ownerLabel;

  /// Leaves out the day, for a list grouped by day.
  final bool timeOnly;

  static IconData _icon(String kind) => switch (kind) {
    'creation' => Icons.add_circle_outline,
    'change' => Icons.edit_outlined,
    'comment' => Icons.chat_bubble_outline,
    'email' => Icons.email_outlined,
    'attachment' => Icons.attach_file,
    'note' => Icons.sticky_note_2_outlined,
    'call' => Icons.phone_outlined,
    _ => Icons.circle_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final at = activity.at;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_icon(activity.kind), size: 20, color: muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(activity.text, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  [
                    if (activity.owner.isNotEmpty) ownerLabel(activity.owner),
                    if (at != null)
                      timeOnly ? DateFormat('HH:mm').format(at) : crmTimeLabel(at),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
