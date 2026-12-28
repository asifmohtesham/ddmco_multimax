import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_outcome_draft.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_when_picker.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';

/// Whether [draft] may be dropped; asks when that loses a typed note.
Future<bool> mayDropCrmOutcome(CrmOutcomeDraft draft) async =>
    !draft.isSaving.value &&
    (!draft.hasUnsavedText || await confirmDiscardCrmNote());

/// Records a call or chat and its follow-up in a sheet: everything at once, or
/// with [stepByStep] one question at a time over the whole screen.
Future<void> showCrmOutcomeSheet(
  CrmOutcomeDraft draft, {
  bool stepByStep = false,
  required ValueSetter<CrmOutcomeDraft> onSaved,
  Widget? assignee,
}) => Get.bottomSheet(
  SheetStatusBarGap(
    child: _OutcomeSheet(
      draft: draft,
      stepByStep: stepByStep,
      onSaved: onSaved,
      assignee: assignee,
    ),
  ),
  isScrollControlled: true,
  // A swipe would close it without asking about typed text.
  enableDrag: false,
);

class _OutcomeSheet extends StatefulWidget {
  const _OutcomeSheet({
    required this.draft,
    required this.stepByStep,
    required this.onSaved,
    this.assignee,
  });

  final CrmOutcomeDraft draft;
  final bool stepByStep;
  final ValueSetter<CrmOutcomeDraft> onSaved;
  final Widget? assignee;

  @override
  State<_OutcomeSheet> createState() => _OutcomeSheetState();
}

class _OutcomeSheetState extends State<_OutcomeSheet> {
  Future<void> _close() async {
    if (await mayDropCrmOutcome(widget.draft) && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _saved() {
    if (mounted) Navigator.of(context).pop();
    widget.onSaved(widget.draft);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (widget.stepByStep && widget.draft.canAskAgain) {
        widget.draft.asksHow.value = true;
      } else {
        _close();
      }
    },
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        // Get.bottomSheet itself keeps it above the keyboard.
        child: widget.stepByStep
            ? _OutcomeSteps(
                draft: widget.draft,
                onSaved: _saved,
                onDrop: _close,
                assignee: widget.assignee,
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: CrmOutcomeForm(
                  draft: widget.draft,
                  onSaved: _saved,
                  onDrop: _close,
                  assignee: widget.assignee,
                ),
              ),
      ),
    ),
  );
}

/// The parts both ways of asking share.
mixin _OutcomeParts {
  CrmOutcomeDraft get draft;
  VoidCallback get onSaved;
  VoidCallback get onDrop;
  Widget? get assignee;

  Future<void> save() async {
    if (await draft.save()) onSaved();
  }

  static IconData _icon(String status) => switch (status) {
    'Completed' => Icons.phone_in_talk_outlined,
    'No Answer' => Icons.phone_missed_outlined,
    _ => Icons.phone_disabled_outlined,
  };

  /// The chosen outcome as text, once it can no longer change.
  Widget chosen(BuildContext context) {
    final status = draft.status.value ?? '';
    return Row(
      children: [
        Icon(_icon(status), size: 20, color: context.scheme.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            CrmContactOutcome.statuses[status] ?? status,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    );
  }

  Widget ownNumber() => TextField(
    controller: draft.number,
    keyboardType: TextInputType.phone,
    decoration: const InputDecoration(
      labelText: 'Your phone number',
      helperText: 'Asked once, for the call log',
    ),
  );

  Widget note({int lines = 2}) => TextField(
    controller: draft.text,
    enabled: !draft.isSaving.value,
    minLines: lines,
    maxLines: 6,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: draft.isCall ? 'Note (optional)' : 'Note',
      alignLabelWithHint: true,
    ),
  );

  Widget finishBox() => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: draft.finishes,
    onChanged: draft.isSaving.value
        ? null
        : (value) => draft.finishes = value ?? false,
    title: Text('Finish “${draft.current?.title}”'),
  );

  /// The follow-up time, or what was already saved of it.
  Widget when(BuildContext context, {VoidCallback? onPicked}) {
    final small = Theme.of(
      context,
    ).textTheme.labelLarge?.copyWith(color: context.scheme.textMuted);
    final due = draft.due.value;
    if (draft.isDueSaved.value && due != null) {
      return Text(
        'Follow-up set for ${crmDueLabel(due, DateTime.now())}',
        style: Theme.of(context).textTheme.titleSmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          draft.moves ? 'Move the follow-up to' : 'Next follow-up',
          style: small,
        ),
        const SizedBox(height: 8),
        CrmWhenPicker(
          value: due,
          retry: draft.isRetry,
          enabled: !draft.isSaving.value,
          onChanged: (at) {
            // A second tap takes the choice back, unless the tap saves.
            draft.due.value = onPicked == null && at == due ? null : at;
            onPicked?.call();
          },
        ),
        if (draft.asksAssignee && !draft.moves && assignee != null) assignee!,
      ],
    );
  }

  Widget? problem(BuildContext context) {
    final error = draft.error.value;
    if (error == null) return null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? AppColors.red300 : AppColors.red700;
    final saved = draft.isDueSaved.value
        ? 'The new follow-up is saved, but the old one is not finished.'
        : draft.due.value == null
        ? 'The old follow-up is not finished.'
        : draft.isCall
        ? 'The call is logged, but the follow-up is not saved.'
        : 'The follow-up is not saved.';
    return Semantics(
      liveRegion: true,
      child: Text(
        draft.hasFollowUpFailed.value ? '$saved $error' : error,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: ink),
      ),
    );
  }

  String get dropLabel => draft.outcome.sentStatus.value != null
      ? 'Skip the rest'
      : draft.isCall
      ? "Don't log"
      : 'No note';

  Widget saveButton() => AsyncFilledButton(
    busy: draft.isSaving,
    onPressed: save,
    icon: const Icon(Icons.check),
    label: draft.hasFollowUpFailed.value ? 'Try again' : 'Save',
    loadingLabel: 'Saving',
    style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
  );
}

/// Outcome, follow-up and note together.
class CrmOutcomeForm extends StatelessWidget with _OutcomeParts {
  const CrmOutcomeForm({
    super.key,
    required this.draft,
    required this.onSaved,
    required this.onDrop,
    this.assignee,
  });

  @override
  final CrmOutcomeDraft draft;
  @override
  final VoidCallback onSaved;
  @override
  final VoidCallback onDrop;
  @override
  final Widget? assignee;

  @override
  Widget build(BuildContext context) => Obx(() {
    final sent = draft.outcome.sentStatus.value != null;
    final error = problem(context);
    final canFinish = draft.current != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          draft.isCall ? 'How did the call go?' : 'How did the chat go?',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (draft.isCall) ...[
          if (sent) chosen(context) else _outcomes(context),
          const SizedBox(height: 16),
          if (draft.asksNumber.value && !sent) ...[
            ownNumber(),
            const SizedBox(height: 16),
          ],
        ],
        when(context),
        if (canFinish) finishBox(),
        const SizedBox(height: 12),
        if (!draft.outcome.isNoteSaved.value) note(),
        if (error != null) ...[const SizedBox(height: 8), error],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: draft.isSaving.value ? null : onDrop,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(dropLabel, textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: saveButton()),
          ],
        ),
      ],
    );
  });

  Widget _outcomes(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final entry in CrmContactOutcome.statuses.entries)
        ChoiceChip(
          avatar: Icon(_OutcomeParts._icon(entry.key), size: 18),
          showCheckmark: false,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          label: Text(entry.value),
          selected: draft.status.value == entry.key,
          onSelected: draft.isSaving.value
              ? null
              : (_) => draft.choose(entry.key),
        ),
    ],
  );
}

/// One question at a time; choosing the time saves.
class _OutcomeSteps extends StatefulWidget {
  const _OutcomeSteps({
    required this.draft,
    required this.onSaved,
    required this.onDrop,
    this.assignee,
  });

  final CrmOutcomeDraft draft;
  final VoidCallback onSaved;
  final VoidCallback onDrop;
  final Widget? assignee;

  @override
  State<_OutcomeSteps> createState() => _OutcomeStepsState();
}

class _OutcomeStepsState extends State<_OutcomeSteps> with _OutcomeParts {
  @override
  CrmOutcomeDraft get draft => widget.draft;
  @override
  VoidCallback get onSaved => widget.onSaved;
  @override
  VoidCallback get onDrop => widget.onDrop;
  @override
  Widget? get assignee => widget.assignee;

  void _answer(String status) {
    draft.choose(status);
    draft.error.value = draft.problem;
    if (draft.error.value == null) draft.asksHow.value = false;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final asksHow = draft.asksHow.value;
    final canGoBack = draft.canAskAgain;
    final error = problem(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: canGoBack ? 'Previous question' : 'Close',
                onPressed: draft.isSaving.value
                    ? null
                    : canGoBack
                    ? () => draft.asksHow.value = true
                    : onDrop,
                icon: Icon(canGoBack ? Icons.arrow_back : Icons.close),
              ),
              Expanded(
                child: Text(
                  asksHow ? 'How did it go?' : 'When next?',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          // At the bottom, near the thumb; scrolls when it does not fit.
          child: SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: asksHow ? _how(error) : _whenNext(context, error),
            ),
          ),
        ),
      ],
    );
  });

  List<Widget> _how(Widget? error) => [
    if (draft.asksNumber.value) ...[ownNumber(), const SizedBox(height: 16)],
    if (error != null) ...[error, const SizedBox(height: 16)],
    for (final entry in CrmContactOutcome.statuses.entries) ...[
      CrmChoiceButton(
        icon: _OutcomeParts._icon(entry.key),
        label: entry.value,
        selected: draft.status.value == entry.key,
        height: 80,
        onTap: () => _answer(entry.key),
      ),
      const SizedBox(height: 12),
    ],
    TextButton(
      onPressed: onDrop,
      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
      child: Text("$dropLabel this call"),
    ),
  ];

  List<Widget> _whenNext(BuildContext context, Widget? error) {
    final canFinish = draft.current != null;
    return [
      if (draft.isCall) ...[chosen(context), const SizedBox(height: 16)],
      if (!draft.outcome.isNoteSaved.value) ...[
        note(lines: 3),
        const SizedBox(height: 8),
      ],
      if (canFinish) finishBox(),
      const SizedBox(height: 8),
      when(context, onPicked: save),
      if (error != null) ...[const SizedBox(height: 12), error],
      const SizedBox(height: 16),
      if (draft.isSaving.value || draft.due.value != null) ...[
        saveButton(),
        const SizedBox(height: 8),
      ],
      if (!draft.isDueSaved.value)
        OutlinedButton(
          onPressed: draft.isSaving.value
              ? null
              : () {
                  draft.due.value = null;
                  save();
                },
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          child: const Text('No follow-up'),
        ),
    ];
  }
}
