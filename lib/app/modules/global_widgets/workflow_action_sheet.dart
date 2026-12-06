import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/workflow_action.dart';

/// Confirms a workflow [action] and collects its inputs, drawn from the
/// server's description of the action (see [WorkflowAction]). With no
/// inputs it is a plain confirmation.
///
/// Resolves to the entered values by fieldname (blank optional inputs left
/// out) on Confirm, or `null` when dismissed. [options] holds the loaded
/// choices of each Link input by fieldname.
Future<Map<String, String>?> showWorkflowActionSheet(
  BuildContext context,
  WorkflowAction action, {
  Map<String, WorkflowInputOptions> options = const {},
}) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    backgroundColor: context.scheme.fg,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => WorkflowActionSheet(action: action, options: options),
  );
}

/// The icon for a transition's `custom_action_icon`; a name this app does
/// not know gets a plain arrow.
IconData workflowActionIcon(String? name) => switch (name) {
  'undo' => Icons.undo,
  'done' => Icons.done,
  'close' => Icons.close,
  'local_shipping' => Icons.local_shipping_outlined,
  'storefront' => Icons.storefront_outlined,
  'assignment_return' => Icons.assignment_return_outlined,
  'task_alt' => Icons.task_alt,
  _ => Icons.arrow_forward,
};

class WorkflowActionSheet extends StatefulWidget {
  const WorkflowActionSheet({
    super.key,
    required this.action,
    this.options = const {},
  });

  final WorkflowAction action;
  final Map<String, WorkflowInputOptions> options;

  @override
  State<WorkflowActionSheet> createState() => _WorkflowActionSheetState();
}

class _WorkflowActionSheetState extends State<WorkflowActionSheet> {
  final _text = <String, TextEditingController>{};
  final _choice = <String, String?>{};

  List<WorkflowActionInput> get _inputs => widget.action.inputs;

  @override
  void initState() {
    super.initState();
    for (final input in _inputs) {
      switch (input.type) {
        case WorkflowInputType.data:
        case WorkflowInputType.smallText:
          final controller = TextEditingController(
            text: input.defaultValue ?? '',
          )..addListener(_changed);
          _text[input.fieldname] = controller;
        case WorkflowInputType.select:
          final value = input.defaultValue;
          _choice[input.fieldname] =
              input.options.any((option) => option.value == value)
              ? value
              : null;
        case WorkflowInputType.link:
          final loaded = widget.options[input.fieldname];
          final value = loaded?.defaultValue;
          _choice[input.fieldname] = loaded?.contains(value) == true
              ? value
              : null;
      }
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _valueOf(WorkflowActionInput input) {
    if (!input.isText) return _choice[input.fieldname] ?? '';
    final raw = _text[input.fieldname]?.text ?? '';
    // A one-line field keeps names tidy; a Small Text keeps its lines.
    return input.type == WorkflowInputType.data
        ? raw.trim().replaceAll(RegExp(r'\s+'), ' ')
        : raw.trim();
  }

  bool get _canSubmit =>
      _inputs.every((input) => !input.required || _valueOf(input).isNotEmpty);

  void _confirm() {
    if (!_canSubmit || ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).pop(<String, String>{
      for (final input in _inputs)
        if (_valueOf(input).isNotEmpty) input.fieldname: _valueOf(input),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    final fieldText = theme.textTheme.bodyLarge?.copyWith(color: scheme.text);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.textMuted);
    // Keep text fields above the keyboard.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    InputDecoration decoration(WorkflowActionInput input) => InputDecoration(
      labelText: input.label,
      helperText: input.description,
      helperMaxLines: 3,
      labelStyle: TextStyle(color: scheme.textMuted),
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: scheme.subtle,
    );

    Widget dropdown(
      WorkflowActionInput input,
      List<WorkflowInputOption> choices,
    ) {
      return DropdownButtonFormField<String>(
        key: ValueKey('workflow-input-${input.fieldname}'),
        initialValue: _choice[input.fieldname],
        isExpanded: true,
        dropdownColor: scheme.fg,
        style: fieldText,
        decoration: decoration(input),
        items: [
          for (final option in choices)
            DropdownMenuItem(
              value: option.value,
              child: Text(option.label, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) => setState(() => _choice[input.fieldname] = value),
      );
    }

    Widget field(WorkflowActionInput input) {
      switch (input.type) {
        case WorkflowInputType.data:
        case WorkflowInputType.smallText:
          final multiline = input.type == WorkflowInputType.smallText;
          return TextField(
            key: ValueKey('workflow-input-${input.fieldname}'),
            controller: _text[input.fieldname],
            maxLength: input.maxLength,
            minLines: multiline ? 2 : 1,
            maxLines: multiline ? 5 : 1,
            textCapitalization: multiline
                ? TextCapitalization.sentences
                : TextCapitalization.words,
            textInputAction: multiline
                ? TextInputAction.newline
                : TextInputAction.done,
            onSubmitted: multiline ? null : (_) => _confirm(),
            style: fieldText,
            decoration: decoration(input),
          );
        case WorkflowInputType.select:
          return dropdown(input, input.options);
        case WorkflowInputType.link:
          final choices = widget.options[input.fieldname]?.options ?? const [];
          if (choices.isEmpty) {
            return Text(
              'No ${input.label} available',
              key: ValueKey('workflow-input-${input.fieldname}-empty'),
              style: muted,
            );
          }
          return dropdown(input, choices);
      }
    }

    final help =
        widget.action.help ?? 'It moves to ${widget.action.nextState}.';
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + keyboard),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.action.label,
              style: theme.textTheme.titleLarge?.copyWith(color: scheme.text),
            ),
            const SizedBox(height: 16),
            Text(help, style: muted),
            for (final input in _inputs) ...[
              const SizedBox(height: 16),
              field(input),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _canSubmit ? _confirm : null,
              child: const Text('Confirm'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: TextButton.styleFrom(foregroundColor: scheme.textMuted),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
