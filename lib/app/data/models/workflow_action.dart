import 'dart:convert';

/// A workflow action the server offers on a document, read from one
/// `frappe.model.workflow.get_transitions` row.
///
/// Nothing here names a particular workflow: the action's inputs, help text
/// and icon come from three custom fields on the standard Workflow Transition
/// child table (`custom_action_inputs`, `custom_action_help`,
/// `custom_action_icon`). A new or changed action therefore needs no app
/// release, as long as its inputs use the field types in [WorkflowInputType].
class WorkflowAction {
  const WorkflowAction({
    required this.label,
    required this.nextState,
    this.help,
    this.icon,
    this.inputs = const [],
    this.unsupportedReason,
  });

  /// The action name, as `apply_workflow` expects it.
  final String label;

  /// The state the document moves to.
  final String nextState;

  /// The explanation shown before the action is applied.
  final String? help;

  /// An icon name from the transition's `custom_action_icon` select.
  final String? icon;

  /// What the user fills in before the action is applied; empty for a plain
  /// confirmation.
  final List<WorkflowActionInput> inputs;

  /// Set when the server describes an input this app cannot draw (an unknown
  /// field type or malformed JSON). The action is shown but cannot be used:
  /// applying it without its input would only fail on the server.
  final String? unsupportedReason;

  bool get isSupported => unsupportedReason == null;

  /// Reads one transition row; `null` when the row has no action or no
  /// next state.
  static WorkflowAction? fromTransition(Object? row) {
    if (row is! Map) return null;
    final label = _text(row['action']);
    final nextState = _text(row['next_state']);
    if (label == null || nextState == null) return null;
    List<WorkflowActionInput> inputs = const [];
    String? unsupported;
    try {
      inputs = WorkflowActionInput.parseList(row['custom_action_inputs']);
    } on FormatException catch (error) {
      unsupported = error.message;
    }
    return WorkflowAction(
      label: label,
      nextState: nextState,
      help: _text(row['custom_action_help']),
      icon: _text(row['custom_action_icon']),
      inputs: inputs,
      unsupportedReason: unsupported,
    );
  }

  /// Actions are identified by their name: Frappe returns one transition row
  /// per role, so a user with two allowed roles sees each action twice.
  @override
  bool operator ==(Object other) =>
      other is WorkflowAction && other.label == label;

  @override
  int get hashCode => label.hashCode;

  @override
  String toString() => 'WorkflowAction($label → $nextState)';
}

/// The input field types the app can draw. Anything else makes the action
/// unsupported in this app version.
enum WorkflowInputType {
  data('Data'),
  smallText('Small Text'),
  select('Select'),
  link('Link');

  const WorkflowInputType(this.fieldtype);

  final String fieldtype;

  static WorkflowInputType? fromFieldtype(Object? value) {
    for (final type in values) {
      if (type.fieldtype == value) return type;
    }
    return null;
  }
}

/// One choice of a Select or Link input.
class WorkflowInputOption {
  const WorkflowInputOption({required this.value, required this.label});

  final String value;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is WorkflowInputOption &&
      other.value == value &&
      other.label == label;

  @override
  int get hashCode => Object.hash(value, label);
}

/// The choices loaded for a Link input, with an optional preselected value.
class WorkflowInputOptions {
  const WorkflowInputOptions({required this.options, this.defaultValue});

  final List<WorkflowInputOption> options;
  final String? defaultValue;

  bool contains(String? value) =>
      value != null && options.any((option) => option.value == value);
}

/// One input of a workflow action, in Frappe's own field format so Desk and
/// the app can share one description.
class WorkflowActionInput {
  const WorkflowActionInput({
    required this.fieldname,
    required this.label,
    required this.type,
    this.required = false,
    this.maxLength,
    this.defaultValue,
    this.description,
    this.options = const [],
    this.linkDoctype,
    this.filters,
    this.optionsMethod,
  });

  /// The key the value is sent under in the `apply_workflow` doc.
  final String fieldname;
  final String label;
  final WorkflowInputType type;
  final bool required;

  /// Data / Small Text only: the longest value accepted.
  final int? maxLength;
  final String? defaultValue;
  final String? description;

  /// Select only: the fixed choices.
  final List<WorkflowInputOption> options;

  /// Link only: the DocType searched for choices.
  final String? linkDoctype;

  /// Link only: filters for the search.
  final Map<String, dynamic>? filters;

  /// Link only: a whitelisted method that returns `{options, default}`.
  final String? optionsMethod;

  bool get isText =>
      type == WorkflowInputType.data || type == WorkflowInputType.smallText;

  /// Parses `custom_action_inputs`: blank means no inputs; anything that is
  /// not a list of fields this app can draw throws [FormatException] with a
  /// user-facing reason.
  static List<WorkflowActionInput> parseList(Object? raw) {
    Object? decoded = raw;
    if (raw == null) return const [];
    if (raw is String) {
      if (raw.trim().isEmpty) return const [];
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        throw const FormatException(
          'Its inputs are not valid JSON. Ask an administrator to fix the '
          'workflow.',
        );
      }
    }
    if (decoded is! List) {
      throw const FormatException(
        'Its inputs are not a list. Ask an administrator to fix the workflow.',
      );
    }
    final inputs = <WorkflowActionInput>[];
    final names = <String>{};
    for (final field in decoded) {
      final input = fromJson(field);
      if (!names.add(input.fieldname)) {
        throw FormatException(
          'Its input ${input.fieldname} appears twice. Ask an administrator '
          'to fix the workflow.',
        );
      }
      inputs.add(input);
    }
    return List.unmodifiable(inputs);
  }

  static WorkflowActionInput fromJson(Object? field) {
    if (field is! Map) {
      throw const FormatException(
        'One of its inputs is not a field. Ask an administrator to fix the '
        'workflow.',
      );
    }
    final fieldname = _text(field['fieldname']);
    if (fieldname == null) {
      throw const FormatException(
        'One of its inputs has no fieldname. Ask an administrator to fix the '
        'workflow.',
      );
    }
    final type = WorkflowInputType.fromFieldtype(field['fieldtype']);
    if (type == null) {
      throw FormatException(
        'It asks for a ${field['fieldtype'] ?? 'field'} input this app version '
        'cannot show. Update the app to use it.',
      );
    }
    final label = _text(field['label']) ?? fieldname;
    final required = field['reqd'] == true || field['reqd'] == 1;
    final length = field['length'];
    final maxLength = length is int
        ? length
        : (length is String ? int.tryParse(length) : null);
    final rawFilters = field['filters'];
    String? linkDoctype;
    var options = const <WorkflowInputOption>[];
    if (type == WorkflowInputType.select) {
      options = _selectOptions(field['options']);
      if (options.isEmpty) {
        throw FormatException(
          'Its $label input has no choices. Ask an administrator to fix the '
          'workflow.',
        );
      }
    } else if (type == WorkflowInputType.link) {
      linkDoctype = _text(field['options']);
      if (linkDoctype == null) {
        throw FormatException(
          'Its $label input names no DocType. Ask an administrator to fix the '
          'workflow.',
        );
      }
    }
    return WorkflowActionInput(
      fieldname: fieldname,
      label: label,
      type: type,
      required: required,
      maxLength: maxLength != null && maxLength > 0 ? maxLength : null,
      defaultValue: _text(field['default']),
      description: _text(field['description']),
      options: options,
      linkDoctype: linkDoctype,
      filters: rawFilters is Map ? Map<String, dynamic>.from(rawFilters) : null,
      optionsMethod: _text(field['options_method']),
    );
  }

  /// Select options as Frappe stores them (one per line) or as a list of
  /// strings or `{value, label}` maps.
  static List<WorkflowInputOption> _selectOptions(Object? raw) {
    final options = <WorkflowInputOption>[];
    final seen = <String>{};
    void add(String? value, String? label) {
      if (value == null || !seen.add(value)) return;
      options.add(WorkflowInputOption(value: value, label: label ?? value));
    }

    if (raw is String) {
      for (final line in raw.split('\n')) {
        add(_text(line), null);
      }
    } else if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          add(_text(entry['value']), _text(entry['label']));
        } else {
          add(_text(entry), null);
        }
      }
    }
    return List.unmodifiable(options);
  }
}

/// A Workflow State as Desk styles it (`Primary`, `Success`, `Warning`,
/// `Danger`, `Info`, `Inverse` or blank).
class WorkflowStateInfo {
  const WorkflowStateInfo({required this.name, this.style});

  final String name;
  final String? style;

  /// Reads the Workflow State docs in a `getdoctype` response's
  /// `__workflow_docs`, in workflow order.
  static List<WorkflowStateInfo> fromWorkflowDocs(Object? docs) {
    if (docs is! List) return const [];
    final states = <WorkflowStateInfo>[];
    final seen = <String>{};
    for (final doc in docs) {
      if (doc is! Map || doc['doctype'] != 'Workflow State') continue;
      final name = _text(doc['name']) ?? _text(doc['workflow_state_name']);
      if (name == null || !seen.add(name)) continue;
      states.add(WorkflowStateInfo(name: name, style: _text(doc['style'])));
    }
    return List.unmodifiable(states);
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
