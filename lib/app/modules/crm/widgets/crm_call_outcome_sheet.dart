import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';

/// Asks how a call or chat went. Closing it records nothing.
Future<void> showCrmCallOutcomeSheet(
  CrmContactOutcome outcome,
  CrmTimelineController timeline,
) => Get.bottomSheet(
  SheetStatusBarGap(
    child: _OutcomeSheet(outcome: outcome, timeline: timeline),
  ),
  isScrollControlled: true,
  // A swipe would close it without asking about typed text.
  enableDrag: false,
);

class _OutcomeSheet extends StatefulWidget {
  const _OutcomeSheet({required this.outcome, required this.timeline});

  final CrmContactOutcome outcome;
  final CrmTimelineController timeline;

  @override
  State<_OutcomeSheet> createState() => _OutcomeSheetState();
}

class _OutcomeSheetState extends State<_OutcomeSheet> {
  final _text = TextEditingController();
  final _number = TextEditingController();
  String _status = CrmContactOutcome.statuses.keys.first;
  bool _asksNumber = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.outcome.isCall) _findNumber();
  }

  Future<void> _findNumber() async {
    final number = await widget.outcome.ownNumber();
    if (mounted && number.isEmpty) setState(() => _asksNumber = true);
  }

  @override
  void dispose() {
    _text.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_text.text.trim().isNotEmpty && !await confirmDiscardCrmNote()) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    final error = await widget.outcome.save(
      widget.timeline,
      status: _status,
      text: _text.text,
      typedNumber: _number.text,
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
    final isCall = widget.outcome.isCall;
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
                Text(
                  isCall
                      ? 'How did the call go?'
                      : 'Add a note about the chat?',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (isCall) ...[
                  Obx(() {
                    final isSent = widget.outcome.sentStatus.value != null;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in CrmContactOutcome.statuses.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: _status == entry.key,
                            onSelected: isSent
                                ? null
                                : (_) => setState(() => _status = entry.key),
                          ),
                        if (isSent)
                          Text(
                            'The outcome was sent and can no longer change.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    );
                  }),
                  const SizedBox(height: 12),
                ],
                if (_asksNumber) ...[
                  TextField(
                    controller: _number,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Your phone number',
                      helperText: 'Asked once, for the call log',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _text,
                  minLines: 3,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: isCall ? 'Note (optional)' : 'Note',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                AsyncFilledButton(
                  busy: widget.outcome.isSaving,
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: 'Save',
                  loadingLabel: 'Saving',
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _close,
                  child: Text(isCall ? "Don't log" : 'No note'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
