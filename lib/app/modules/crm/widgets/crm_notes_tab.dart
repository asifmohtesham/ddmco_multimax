import 'package:flutter/material.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_timeline_tab.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';

class CrmNotesTab extends StatelessWidget {
  const CrmNotesTab({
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
        onPressed: () => showCrmNoteSheet(timeline),
        icon: const Icon(Icons.add),
        label: const Text('Add note'),
      ),
      const SizedBox(height: 12),
      if (data.notes.isEmpty)
        const FormEmptyState(
          icon: Icons.sticky_note_2_outlined,
          message: 'No notes yet.',
        )
      else ...[
        for (final note in data.notes)
          CrmNoteCard(timeline: timeline, note: note, ownerLabel: ownerLabel),
        const CrmEndOfList(),
      ],
    ],
  );

}

/// One note; tapping it opens it.
class CrmNoteCard extends StatelessWidget {
  const CrmNoteCard({
    super.key,
    required this.timeline,
    required this.note,
    required this.ownerLabel,
    this.caption = '',
  });

  final CrmTimelineController timeline;
  final CrmNote note;
  final String Function(String user) ownerLabel;

  /// A line above the note.
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final (heading, body) = note.shown;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showCrmNoteSheet(timeline, note: note),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption.isNotEmpty)
                      Text(
                        caption,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: muted,
                        ),
                      ),
                    Text(heading, style: theme.textTheme.titleSmall),
                    if (body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        body,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      [
                        if (note.owner.isNotEmpty) ownerLabel(note.owner),
                        FormattingHelper.getRelativeTime(note.modified),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              AsyncIconButton(
                busy: timeline.isDeletingNote,
                tooltip: 'Delete note',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(note),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _delete(CrmNote note) async {
    final confirmed = await GlobalDialog.confirm(
      title: 'Delete this note?',
      message: '"${note.title}" will be removed for everyone.',
      confirmText: 'Delete',
      confirmColor: AppColors.red700,
      icon: Icons.delete_outline,
    );
    if (confirmed != true) return;
    final error = await timeline.deleteNote(note.name);
    if (error != null) AppNotification.error(error);
  }
}
