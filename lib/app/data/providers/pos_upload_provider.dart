import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/api_provider.dart';

class PosUploadProvider {
  final ApiProvider _apiProvider = Get.find<ApiProvider>();

  Future<Response> getPosUploads({
    int limit = 50,
    int limitStart = 0,
    Map<String, dynamic>? filters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) async {
    // POS Upload specific logic to exclude cancelled/deleted if needed
    if (filters != null && filters.containsKey('docstatus')) {
      filters.remove('docstatus');
    }

    // Also asks for `total_stock_qty` where the site has it.
    return _apiProvider.getPosUploadList(
      limit: limit,
      limitStart: limitStart,
      filters: filters,
      orFilterTuples: orFilterTuples,
      orderBy: orderBy,
      fields: [
        'name',
        'customer',
        'date',
        'modified',
        'status',
        'total_qty',
        'total_amount',
      ],
    );
  }

  /// Every POS Upload matching [filters], only `total_amount`, so the list
  /// can show a count and total that cover all of them rather than the
  /// loaded page. Plain rows rather than an SQL `SUM`: v16 refuses SQL
  /// functions written as strings, and its dict form is newer than v15.
  Future<Response> getAmountRows(Map<String, dynamic> filters) {
    return _apiProvider.getDocumentList(
      'POS Upload',
      limit: 0,
      fields: ['total_amount'],
      filters: Map.of(filters)..remove('docstatus'),
      orderBy: 'date asc',
    );
  }

  Future<Response> getPosUpload(String name) async {
    return _apiProvider.getPosUpload(name);
  }

  /// The workflow actions the server offers the current user on this POS
  /// Upload, in the server's order. Frappe returns one transition row per
  /// allowed role, so a user with two roles gets each action once.
  Future<List<WorkflowAction>> getDeliveryActions(String name) async {
    final Object? transitions;
    try {
      final response = await _apiProvider.callMethod(
        'frappe.model.workflow.get_transitions',
        params: {
          'doc': jsonEncode({'doctype': 'POS Upload', 'name': name}),
        },
      );
      transitions = _requireSuccess(response)['message'];
    } on DioException catch (error) {
      if (_isMissingWorkflow(error.response)) return [];
      rethrow;
    }
    if (transitions is! List) {
      throw const FormatException('Invalid workflow transitions');
    }
    final actions = <WorkflowAction>{};
    for (final transition in transitions) {
      final action = WorkflowAction.fromTransition(transition);
      if (action != null) actions.add(action);
    }
    return actions.toList();
  }

  // Frappe loads "Workflow None" when this DocType has no active workflow.
  bool _isMissingWorkflow(Response? response) {
    if (response?.statusCode != 404) return false;
    final data = response?.data;
    if (data is! Map || data['exc_type'] != 'DoesNotExistError') return false;
    final rawMessages = data['_server_messages'];
    if (rawMessages is! String) return false;
    try {
      final messages = jsonDecode(rawMessages);
      if (messages is! List || messages.length != 1) return false;
      final rawMessage = messages.single;
      if (rawMessage is! String) return false;
      final message = jsonDecode(rawMessage);
      return message is Map && message['message'] == 'Workflow None not found';
    } on FormatException {
      return false;
    }
  }

  /// Option methods the app may call for a Link input. CLAUDE.md allows only
  /// standard methods plus the site methods the app already called; a field
  /// naming any other method falls back to the standard Link search.
  static const optionMethods = {'pos_upload_delivery_drivers'};

  /// The choices of a Link input of [action] on POS Upload [name]: from its
  /// `options_method` when the app knows it, else from the standard Link
  /// search with the field's filters.
  Future<WorkflowInputOptions> getActionInputOptions(
    String name,
    WorkflowAction action,
    WorkflowActionInput input,
  ) async {
    final method = input.optionsMethod;
    if (method != null && optionMethods.contains(method)) {
      final response = await _apiProvider.callMethod(
        method,
        params: {
          'doctype': 'POS Upload',
          'name': name,
          'action': action.label,
          'fieldname': input.fieldname,
        },
      );
      final message = _requireSuccess(response)['message'];
      if (message is! Map || message['options'] is! List) {
        throw FormatException('Invalid options for ${input.label}');
      }
      final options = _uniqueOptions([
        for (final row in message['options'] as List)
          if (row is Map) _option(row['value'], row['label']),
      ]);
      final serverDefault = message['default'];
      final preferred = serverDefault is String
          ? serverDefault
          : input.defaultValue;
      return WorkflowInputOptions(
        options: options,
        defaultValue: options.any((o) => o.value == preferred)
            ? preferred
            : null,
      );
    }
    final response = await _apiProvider.callMethod(
      'frappe.desk.search.search_link',
      params: {
        'doctype': input.linkDoctype,
        'txt': '',
        if (input.filters != null) 'filters': jsonEncode(input.filters),
        'page_length': 200,
        'reference_doctype': 'POS Upload',
      },
    );
    final body = _requireSuccess(response);
    // v16 returns the rows as `message`; older versions as `results`.
    final rows = body['message'] is List ? body['message'] : body['results'];
    if (rows is! List) {
      throw FormatException('Invalid options for ${input.label}');
    }
    final options = _uniqueOptions([
      for (final row in rows)
        if (row is Map)
          _option(
            row['value'],
            _nonBlank(row['description']) ?? _nonBlank(row['label']),
          ),
    ]);
    return WorkflowInputOptions(
      options: options,
      defaultValue: options.any((o) => o.value == input.defaultValue)
          ? input.defaultValue
          : null,
    );
  }

  WorkflowInputOption? _option(Object? value, Object? label) {
    final v = _nonBlank(value);
    if (v == null) return null;
    return WorkflowInputOption(value: v, label: _nonBlank(label) ?? v);
  }

  List<WorkflowInputOption> _uniqueOptions(
    Iterable<WorkflowInputOption?> options,
  ) {
    final seen = <String>{};
    return [
      for (final option in options)
        if (option != null && seen.add(option.value)) option,
    ];
  }

  String? _nonBlank(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Applies [action] to [upload] at its loaded revision. [values] holds the
  /// action's inputs by fieldname; each non-blank one goes into the request
  /// doc, where the workflow's server task reads it.
  Future<PosUpload> applyDeliveryAction(
    PosUpload upload,
    WorkflowAction action,
    Map<String, String> values,
  ) async {
    String valueOf(WorkflowActionInput input) =>
        values[input.fieldname]?.trim() ?? '';
    for (final input in action.inputs) {
      if (input.required && valueOf(input).isEmpty) {
        throw ArgumentError('${action.label} requires ${input.label}');
      }
    }
    final response = await _apiProvider.callMethodPost(
      'frappe.model.workflow.apply_workflow',
      jsonBody: true,
      params: {
        'action': action.label,
        'doc': {
          'doctype': 'POS Upload',
          'name': upload.name,
          'modified': upload.modified,
          for (final input in action.inputs)
            if (valueOf(input).isNotEmpty) input.fieldname: valueOf(input),
        },
      },
    );
    final doc = _requireSuccess(response)['message'];
    if (doc is! Map<String, dynamic> ||
        doc['name'] != upload.name ||
        doc['modified'] is! String ||
        (doc['modified'] as String).isEmpty) {
      throw const FormatException('Invalid saved POS Upload');
    }
    return PosUpload.fromJson(doc);
  }

  static Future<void>? _workflowStatesLoad;

  /// Test hook: forget the once-per-run load.
  static void resetWorkflowStatesLoad() => _workflowStatesLoad = null;

  /// Loads the POS Upload workflow's states once per app run into
  /// [PosUpload.setWorkflowStates], so a state added on the server gets a
  /// filter chip and its Desk colour. Failures are silent: the built-in
  /// statuses still work, and the next call tries again.
  Future<void> loadWorkflowStates() {
    return _workflowStatesLoad ??= () async {
      try {
        final response = await _apiProvider.getDocTypeMeta('POS Upload');
        final data = response.data;
        final docs = data is Map ? data['docs'] : null;
        if (docs is! List) throw const FormatException('No DocType meta');
        for (final doc in docs) {
          if (doc is Map && doc['name'] == 'POS Upload') {
            PosUpload.setWorkflowStates(
              WorkflowStateInfo.fromWorkflowDocs(doc['__workflow_docs']),
            );
            return;
          }
        }
      } catch (_) {
        _workflowStatesLoad = null;
      }
    }();
  }

  Future<Map<String, dynamic>?> getDeliveryDocinfo(String name) async {
    final response = await _apiProvider.callMethod(
      'frappe.desk.form.load.get_docinfo',
      params: {'doctype': 'POS Upload', 'name': name},
    );
    final docinfo = _requireSuccess(response)['docinfo'];
    return docinfo is Map<String, dynamic> ? docinfo : null;
  }

  Map _requireSuccess(Response response) {
    if (response.statusCode != 200) {
      throw DioException.badResponse(
        statusCode: response.statusCode ?? 0,
        requestOptions: response.requestOptions,
        response: response,
      );
    }
    final data = response.data;
    if (data is! Map) throw const FormatException('Invalid Frappe response');
    return data;
  }

  Future<Response> updatePosUpload(
    String name,
    Map<String, dynamic> data,
  ) async {
    return _apiProvider.updateDocument('POS Upload', name, data);
  }

  /// Whether the current session user may write (update) the specific
  /// POS Upload [name]. Fail-closed: returns `false` on any network or
  /// permission error.
  Future<bool> canWrite(String name) async {
    try {
      final res = await _apiProvider.hasDocPermission(
        'POS Upload',
        name,
        'write',
      );
      return ApiProvider.parseHasDocPermissionResponse(res.data);
    } catch (_) {
      return false;
    }
  }

  /// Whether a user holding [userRoles] may write the `status` field, which
  /// is permlevel-gated on the server (doc-level write alone is not enough —
  /// Frappe silently discards higher-permlevel changes from users without a
  /// write rule at that level). Complements [canWrite]; both must pass
  /// before the Status control is enabled. Fail-closed on any error.
  Future<bool> canWriteStatusField(Set<String> userRoles) async {
    try {
      final meta = await _apiProvider.getDocTypeMeta('POS Upload');
      return ApiProvider.fieldWriteGranted(
        meta.data,
        'POS Upload',
        'status',
        userRoles,
      );
    } catch (_) {
      return false;
    }
  }
}
