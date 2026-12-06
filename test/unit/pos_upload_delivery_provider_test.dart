import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/csrf_interceptor.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';

const _name = 'ML-ZZTEST-P1A-261125-A';
const _revision = '2026-11-25 19:20:11.123456';
const _getTransitions = '/api/method/frappe.model.workflow.get_transitions';
const _getDrivers = '/api/method/pos_upload_delivery_drivers';
const _searchLink = '/api/method/frappe.desk.search.search_link';
const _getDoctype = '/api/method/frappe.desk.form.load.getdoctype';
const _apply = '/api/method/frappe.model.workflow.apply_workflow';
const _docinfo = '/api/method/frappe.desk.form.load.get_docinfo';

const _driverInput = {
  'fieldname': 'pos_delivery_driver',
  'label': 'Driver',
  'fieldtype': 'Link',
  'options': 'Driver',
  'reqd': 1,
  'filters': {'status': 'Active'},
  'options_method': 'pos_upload_delivery_drivers',
};
const _reasonInput = {
  'fieldname': 'pos_delivery_reason',
  'label': 'Return Reason',
  'fieldtype': 'Select',
  'options': 'Late\nRejected\nOther',
  'reqd': 1,
};
const _collectorInput = {
  'fieldname': 'pos_delivery_collected_by',
  'label': 'Collected by (optional)',
  'fieldtype': 'Data',
  'length': 140,
};

/// A get_transitions row as staging returned it on 2026-12-06 (v16.60), with
/// the Workflow Transition custom fields.
Map<String, Object?> _row(
  String action,
  String nextState, {
  String allowed = 'Stock Manager',
  List<Map<String, Object?>> inputs = const [],
  String? help,
  String? icon,
}) => {
  'name': 'tr-$action-$allowed',
  'doctype': 'Workflow Transition',
  'parent': 'POS Upload Delivery',
  'state': 'Out for Delivery',
  'action': action,
  'next_state': nextState,
  'allowed': allowed,
  'allow_self_approval': 1,
  'condition': null,
  'custom_action_inputs': inputs.isEmpty
      ? ''
      : const JsonEncoder.withIndent(' ').convert(inputs),
  'custom_action_help': help,
  'custom_action_icon': icon,
};

WorkflowAction _action(Map<String, Object?> row) =>
    WorkflowAction.fromTransition(row)!;

class _WorkflowServer implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final applyBodies = <String>[];
  Object transitions = [
    _row(
      'Delivery Return',
      'To Deliver',
      allowed: 'Delivery Dispatcher',
      inputs: [_driverInput, _reasonInput],
      icon: 'assignment_return',
    ),
    _row(
      'Delivery Return',
      'To Deliver',
      inputs: [_driverInput, _reasonInput],
      icon: 'assignment_return',
    ),
    _row('Delivered', 'Delivered', inputs: [_driverInput], icon: 'done'),
    _row(
      'Undo Dispatch',
      'To Deliver',
      help: 'It goes back to To Deliver. No alert is sent.',
      icon: 'undo',
    ),
    {'action': '', 'next_state': 'Nowhere'},
    'not a row',
  ];
  Map<String, Object?> searchResponse = {
    'message': [
      {'value': 'DRV-1', 'description': 'Driver One', 'label': 'DRV-1'},
      {'value': 'DRV-2', 'description': '', 'label': 'DRV-2'},
      {'value': 'DRV-1', 'description': 'Driver One', 'label': 'DRV-1'},
    ],
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    switch (options.path) {
      case _getTransitions:
        return _json({'message': transitions});
      case _getDrivers:
        return _json({
          'message': {
            'drivers': [
              {'name': 'DRV-1', 'full_name': 'Driver One'},
              {'name': 'DRV-2', 'full_name': 'Driver Two'},
            ],
            'default_driver': 'DRV-2',
            'options': [
              {'value': 'DRV-1', 'label': 'Driver One'},
              {'value': 'DRV-2', 'label': 'Driver Two'},
            ],
            'default': 'DRV-2',
          },
        });
      case _searchLink:
        return _json(searchResponse);
      case _getDoctype:
        return _json({
          'docs': [
            {
              'name': 'POS Upload',
              '__workflow_docs': [
                {'doctype': 'Workflow', 'name': 'POS Upload Delivery'},
                {'doctype': 'Workflow State', 'name': 'Pending', 'style': ''},
                {
                  'doctype': 'Workflow State',
                  'name': 'To Deliver',
                  'style': 'Warning',
                },
                {
                  'doctype': 'Workflow State',
                  'name': 'On Hold',
                  'style': 'Danger',
                },
                {
                  'doctype': 'Workflow State',
                  'name': 'Cancelled',
                  'style': 'Danger',
                },
              ],
            },
          ],
        });
      case _apply:
        final body = await utf8.decoder.bind(requestStream!).join();
        applyBodies.add(body);
        if (options.headers[CsrfInterceptor.header] != 'csrf-test-token') {
          return _json({'exc_type': 'CSRFTokenError'}, status: 400);
        }
        return _json({
          'message': {
            'name': _name,
            'status': 'Out for Delivery',
            'modified': '2026-11-25 19:22:33.000001',
          },
        });
      case CsrfInterceptor.deskPath:
        return ResponseBody.fromString(
          '<script>frappe.csrf_token = "csrf-test-token";</script>',
          200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      case _docinfo:
        return _json({
          'docinfo': {'versions': [], 'workflow_logs': []},
        });
      default:
        throw StateError('Unexpected request to ${options.path}');
    }
  }

  static ResponseBody _json(Map<String, dynamic> body, {int status = 200}) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _WorkflowServer server;
  late PosUploadProvider provider;

  setUp(() async {
    final dir = Directory.systemTemp.createTempSync('pos_delivery_cookies_');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(pathProvider, (_) async => dir.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(pathProvider, null);
      dir.deleteSync(recursive: true);
      PosUpload.setWorkflowStates(const []);
      PosUploadProvider.resetWorkflowStatesLoad();
      Get.reset();
    });
    final api = Get.put(ApiProvider());
    await api.initDio();
    server = _WorkflowServer();
    api.dio.httpClientAdapter = server;
    provider = PosUploadProvider();
  });

  test('discovery keeps every server action once, in server order', () async {
    final actions = await provider.getDeliveryActions(_name);
    expect(actions.map((action) => action.label), [
      'Delivery Return',
      'Delivered',
      'Undo Dispatch',
    ]);
    final back = actions.first;
    expect(back.nextState, 'To Deliver');
    expect(back.icon, 'assignment_return');
    expect(back.inputs.map((input) => (input.fieldname, input.type)), [
      ('pos_delivery_driver', WorkflowInputType.link),
      ('pos_delivery_reason', WorkflowInputType.select),
    ]);
    expect(back.inputs.last.options.map((option) => option.value), [
      'Late',
      'Rejected',
      'Other',
    ]);
    expect(actions.last.inputs, isEmpty);
    expect(actions.last.help, 'It goes back to To Deliver. No alert is sent.');

    final request = server.requests.single;
    expect(request.method, 'GET');
    expect(request.path, _getTransitions);
    expect(request.queryParameters.keys, ['doc']);
    expect(jsonDecode(request.queryParameters['doc'] as String), {
      'doctype': 'POS Upload',
      'name': _name,
    });
  });

  test('an unknown input type marks only that action unsupported', () async {
    server.transitions = [
      _row(
        'Proof of Delivery',
        'Delivered',
        inputs: [
          {'fieldname': 'pod', 'fieldtype': 'Attach Image'},
        ],
      ),
      _row('Complete', 'Completed'),
    ];
    final [proof, complete] = await provider.getDeliveryActions(_name);
    expect(proof.isSupported, isFalse);
    expect(proof.unsupportedReason, contains('Attach Image'));
    expect(complete.isSupported, isTrue);
  });

  test('a known options method supplies the choices and default', () async {
    final action = _action(
      _row('Delivered', 'Delivered', inputs: [_driverInput]),
    );
    final options = await provider.getActionInputOptions(
      _name,
      action,
      action.inputs.single,
    );
    expect(options.defaultValue, 'DRV-2');
    expect(options.options, const [
      WorkflowInputOption(value: 'DRV-1', label: 'Driver One'),
      WorkflowInputOption(value: 'DRV-2', label: 'Driver Two'),
    ]);
    final request = server.requests.single;
    expect(request.method, 'GET');
    expect(request.path, _getDrivers);
    expect(request.queryParameters, {
      'doctype': 'POS Upload',
      'name': _name,
      'action': 'Delivered',
      'fieldname': 'pos_delivery_driver',
    });
  });

  test('any other Link input uses the standard Link search', () async {
    final action = _action(
      _row(
        'Delivered',
        'Delivered',
        inputs: [
          {
            ..._driverInput,
            'options_method': 'some_site_method',
            'default': 'DRV-1',
          },
        ],
      ),
    );
    final options = await provider.getActionInputOptions(
      _name,
      action,
      action.inputs.single,
    );
    expect(options.options, const [
      WorkflowInputOption(value: 'DRV-1', label: 'Driver One'),
      WorkflowInputOption(value: 'DRV-2', label: 'DRV-2'),
    ]);
    expect(options.defaultValue, 'DRV-1');
    final request = server.requests.single;
    expect(request.path, _searchLink);
    expect(request.queryParameters['doctype'], 'Driver');
    expect(jsonDecode(request.queryParameters['filters'] as String), {
      'status': 'Active',
    });
  });

  test('the Link search also reads the v15 results envelope', () async {
    server.searchResponse = {
      'results': [
        {'value': 'DRV-9', 'description': 'Driver Nine'},
      ],
    };
    final action = _action(
      _row(
        'Delivered',
        'Delivered',
        inputs: [
          {
            'fieldname': 'pos_delivery_driver',
            'fieldtype': 'Link',
            'options': 'Driver',
          },
        ],
      ),
    );
    final options = await provider.getActionInputOptions(
      _name,
      action,
      action.inputs.single,
    );
    expect(options.options.single.label, 'Driver Nine');
    expect(options.defaultValue, isNull);
  });

  test('apply POSTs only the action inputs, trimmed, through CSRF', () async {
    final action = _action(
      _row(
        'Delivery Return',
        'To Deliver',
        inputs: [_driverInput, _reasonInput, _collectorInput],
      ),
    );
    final result = await provider.applyDeliveryAction(
      PosUpload.fromJson({'name': _name, 'modified': _revision}),
      action,
      const {
        'pos_delivery_driver': ' DRV-2 ',
        'pos_delivery_reason': 'Late',
        'pos_delivery_collected_by': '   ',
        'not_an_input': 'ignored',
      },
    );

    expect(result.modified, '2026-11-25 19:22:33.000001');
    expect(result.status, 'Out for Delivery');
    expect(server.requests.map((request) => (request.method, request.path)), [
      ('POST', _apply),
      ('GET', CsrfInterceptor.deskPath),
      ('POST', _apply),
    ]);
    expect(server.requests.last.contentType, Headers.jsonContentType);
    expect(server.applyBodies.first, server.applyBodies.last);
    expect(jsonDecode(server.applyBodies.last), {
      'action': 'Delivery Return',
      'doc': {
        'doctype': 'POS Upload',
        'name': _name,
        'modified': _revision,
        'pos_delivery_driver': 'DRV-2',
        'pos_delivery_reason': 'Late',
      },
    });
  });

  test('a confirm-only action POSTs just the document identity', () async {
    await provider.applyDeliveryAction(
      PosUpload.fromJson({'name': _name, 'modified': _revision}),
      _action(_row('Undo Pick up', 'To Deliver')),
      const {'pos_delivery_driver': 'DRV-1'},
    );
    expect(jsonDecode(server.applyBodies.last), {
      'action': 'Undo Pick up',
      'doc': {'doctype': 'POS Upload', 'name': _name, 'modified': _revision},
    });
  });

  test('a missing required input is rejected before POST', () async {
    await expectLater(
      provider.applyDeliveryAction(
        PosUpload.fromJson({'name': _name, 'modified': _revision}),
        _action(_row('Delivered', 'Delivered', inputs: [_driverInput])),
        const {},
      ),
      throwsArgumentError,
    );
    expect(server.requests, isEmpty);
  });

  test('workflow states load once and add server-only states', () async {
    await provider.loadWorkflowStates();
    await provider.loadWorkflowStates();
    expect(server.requests.where((r) => r.path == _getDoctype), hasLength(1));
    expect(PosUpload.statuses, [
      'Pending',
      'In Progress',
      'To Deliver',
      'Out for Delivery',
      'Delivered',
      'Completed',
      'On Hold',
      'Cancelled',
    ]);
    expect(PosUpload.workflowStyle('On Hold'), 'Danger');
    expect(PosUpload.workflowStyle('Nowhere'), isNull);
  });

  test('timeline GET reads docinfo from the top-level envelope', () async {
    expect(await provider.getDeliveryDocinfo(_name), {
      'versions': [],
      'workflow_logs': [],
    });
    final request = server.requests.single;
    expect(request.method, 'GET');
    expect(request.path, _docinfo);
    expect(request.queryParameters, {'doctype': 'POS Upload', 'name': _name});
  });
}
