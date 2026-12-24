import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';

/// Writes a new note, or edits [note]. It closes only when the note is saved
/// or the user agrees to drop it.
Future<void> showCrmNoteSheet(
  CrmTimelineController timeline, {
  CrmNote? note,
}) => Get.bottomSheet(
  SheetStatusBarGap(
    child: _NoteSheet(timeline: timeline, note: note),
  ),
  isScrollControlled: true,
  // A swipe would close it without asking.
  enableDrag: false,
);

/// Whether the user agrees to drop what they wrote.
Future<bool> confirmDiscardCrmNote() async =>
    await GlobalDialog.confirm(
      title: 'Discard this note?',
      message: 'What you wrote has not been saved.',
      confirmText: 'Discard',
      confirmColor: AppColors.orange700,
      icon: Icons.warning_amber_rounded,
    ) ??
    false;

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.timeline, this.note});

  final CrmTimelineController timeline;
  final CrmNote? note;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _title = TextEditingController(text: widget.note?.title);
  late final _text = TextEditingController(text: widget.note?.plainText);
  String? _error;

  bool get _changed =>
      _title.text != (widget.note?.title ?? '') ||
      _text.text != (widget.note?.plainText ?? '');

  /// Formatting made in Desk that plain text cannot keep.
  bool get _losesFormatting =>
      _text.text != (widget.note?.plainText ?? '') &&
      RegExp(
        r'<(b|strong|em|i|u|s|ul|ol|table|img|a|h[1-6]|blockquote|pre)\b',
        caseSensitive: false,
      ).hasMatch(widget.note?.content ?? '');

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_changed) {
      if (!await confirmDiscardCrmNote()) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    final error = await widget.timeline.saveNote(
      name: widget.note?.name,
      title: _title.text,
      text: _text.text,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.note == null ? 'New note' : 'Note',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _close,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Title (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  autofocus: widget.note == null,
                  minLines: 4,
                  maxLines: 10,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note',
                    alignLabelWithHint: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (_losesFormatting) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Saving replaces the formatting made in Desk with plain '
                    'text.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                AsyncFilledButton(
                  busy: widget.timeline.isSavingNote,
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: 'Save note',
                  loadingLabel: 'Saving',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
