import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/customer_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/link_field_widget.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_binding.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_screen.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_screen.dart';

class _UnusedApiProvider extends Fake implements ApiProvider {}

class _EmptyCustomerProvider extends Fake implements CustomerProvider {
  @override
  Future<Response> getCustomers({int limit = 0, String? searchTerm}) async =>
      Response(
        requestOptions: RequestOptions(),
        statusCode: 200,
        data: {'data': []},
      );
}

class _OfflineFormController extends PosUploadFormController {
  @override
  Future<void> initRealtimeSync() async {}
}

// Transitions shaped like the server's get_transitions rows, with the
// inputs, help and icons of erp-scripts pos-upload-delivery/records/14-workflow.json.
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
const _noAlert = 'No alert is sent.';

WorkflowAction _transition(
  String action,
  String nextState, {
  List<Map<String, Object?>> inputs = const [],
  String? help,
  String? icon,
}) => WorkflowAction.fromTransition({
  'action': action,
  'next_state': nextState,
  'custom_action_inputs': inputs.isEmpty ? '' : jsonEncode(inputs),
  'custom_action_help': help,
  'custom_action_icon': icon,
})!;

final _outForDelivery = _transition(
  'Out for Delivery',
  'Out for Delivery',
  inputs: [_driverInput],
  help: 'The driver takes the goods out for delivery.',
  icon: 'local_shipping',
);
final _deliveryReturn = _transition(
  'Delivery Return',
  'To Deliver',
  inputs: [_driverInput, _reasonInput],
  help: 'The driver brought the goods back.',
  icon: 'assignment_return',
);
final _delivered = _transition(
  'Delivered',
  'Delivered',
  inputs: [_driverInput],
  help: 'The driver handed the goods to the customer.',
  icon: 'done',
);
final _pickUp = _transition(
  'Pick up',
  'Delivered',
  inputs: [_collectorInput],
  help:
      'The customer collected the goods, so no driver is recorded. '
      'The POS Upload moves to Delivered.',
  icon: 'storefront',
);
final _revertToPending = _transition(
  'Revert to Pending',
  'Pending',
  help:
      'The POS Upload goes back to Pending so it can be edited or '
      're-imported.',
  icon: 'undo',
);
final _complete = _transition(
  'Complete',
  'Completed',
  help: 'The delivered POS Upload is closed as Completed.',
  icon: 'task_alt',
);
final _undoDispatch = _transition(
  'Undo Dispatch',
  'To Deliver',
  help:
      'Use this when the POS Upload was marked Out for Delivery by mistake. '
      'It goes back to To Deliver with the same Delivery Note. $_noAlert',
  icon: 'undo',
);
final _undoDelivered = _transition(
  'Undo Delivered',
  'Out for Delivery',
  help:
      'Use this when the POS Upload was marked Delivered by mistake. It goes '
      'back to Out for Delivery with the same dispatch and Delivery Note. '
      '$_noAlert',
  icon: 'undo',
);
final _undoPickUp = _transition(
  'Undo Pick up',
  'To Deliver',
  help:
      'Use this when the POS Upload was marked picked up by mistake. It goes '
      'back to To Deliver with the same Delivery Note. $_noAlert',
  icon: 'undo',
);

class _DeliveryProvider extends PosUploadProvider {
  static const driverOptions = WorkflowInputOptions(
    options: [
      WorkflowInputOption(value: 'DRV-1', label: 'Driver One'),
      WorkflowInputOption(value: 'DRV-2', label: 'Driver Two'),
    ],
    defaultValue: 'DRV-1',
  );

  String status = 'Out for Delivery';
  String modified = '2026-11-25 19:20:11.123456';
  bool discoveryFails = false;
  List<WorkflowAction> actions = [_deliveryReturn, _delivered];
  Completer<WorkflowInputOptions>? pendingDrivers;
  Completer<PosUpload>? pendingApply;
  DioException? applyError;
  int documentReads = 0;
  int actionReads = 0;
  int auditReads = 0;
  final driverRequests = <WorkflowAction>[];
  final applied = <(WorkflowAction, Map<String, String>)>[];
  final appliedRevisions = <String>[];

  Map<String, dynamic> _pos(String name) => {
    'doctype': 'POS Upload',
    'name': name,
    'status': status,
    'modified': modified,
  };

  @override
  Future<Response> getPosUpload(String name) async {
    documentReads++;
    return Response(
      requestOptions: RequestOptions(path: ''),
      statusCode: 200,
      data: {'data': _pos(name)},
    );
  }

  @override
  Future<List<WorkflowAction>> getDeliveryActions(String name) async {
    actionReads++;
    if (discoveryFails) throw StateError('Transition discovery denied');
    return actions;
  }

  @override
  Future<WorkflowInputOptions> getActionInputOptions(
    String name,
    WorkflowAction action,
    WorkflowActionInput input,
  ) async {
    driverRequests.add(action);
    final pending = pendingDrivers;
    return pending == null ? driverOptions : await pending.future;
  }

  @override
  Future<PosUpload> applyDeliveryAction(
    PosUpload upload,
    WorkflowAction action,
    Map<String, String> values,
  ) async {
    applied.add((action, values));
    appliedRevisions.add(upload.modified);
    if (applyError case final error?) throw error;
    if (pendingApply case final pending?) return pending.future;
    status = action.nextState;
    modified = '2026-11-25 19:20:13.000001';
    actions = [];
    return PosUpload.fromJson(_pos(upload.name));
  }

  @override
  Future<void> loadWorkflowStates() async {}

  @override
  Future<Map<String, dynamic>?> getDeliveryDocinfo(String name) async {
    auditReads++;
    return null;
  }

  @override
  Future<bool> canWrite(String name) async => true;

  @override
  Future<bool> canWriteStatusField(Set<String> userRoles) async => true;
}

class _PagedDeliveryProvider extends _DeliveryProvider {
  static const uploadName = 'PU-0001';
  final listRequests =
      <
        ({int limit, int start, Map<String, dynamic>? filters, String orderBy})
      >[];

  @override
  Future<Response> getPosUploads({
    int limit = 50,
    int limitStart = 0,
    Map<String, dynamic>? filters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) async {
    listRequests.add((
      limit: limit,
      start: limitStart,
      filters: filters,
      orderBy: orderBy,
    ));
    final rows = [
      _pos(uploadName),
      for (var i = 2; i <= 41; i++)
        {
          'name': 'PU-$i',
          'status': 'To Deliver',
          'modified': '2026-11-25 19:19:00',
        },
    ];
    return Response(
      requestOptions: RequestOptions(),
      statusCode: 200,
      data: {'data': rows.skip(limitStart).take(limit).toList()},
    );
  }
}

DioException _applyFailure(int status, Map<String, dynamic> body) {
  final request = RequestOptions(
    path: '/api/method/frappe.model.workflow.apply_workflow',
  );
  return DioException.badResponse(
    statusCode: status,
    requestOptions: request,
    response: Response(requestOptions: request, statusCode: status, data: body),
  );
}

Map<String, dynamic> _serverMessage(String message) => {
  '_server_messages': jsonEncode([
    jsonEncode({'message': message}),
  ]),
};

Future<Map<String, String>?> _selectDriver(
  Map<String, WorkflowInputOptions> options,
) async => {
  'pos_delivery_driver': options['pos_delivery_driver']!.defaultValue!,
};

/// The dropdown of a sheet input.
Finder _dropdown(String fieldname) => find.descendant(
  of: find.byKey(ValueKey('workflow-input-$fieldname')),
  matching: find.byType(DropdownButton<String>),
);

/// The standard Link field of the driver input, and the name it shows.
final _driver = find.byKey(
  const ValueKey('workflow-input-pos_delivery_driver'),
);
String _driverShown(WidgetTester tester) =>
    tester.widget<LinkFieldWidget>(_driver).controller.text;

Finder _driverRow(String name) => find.descendant(
  of: find.byType(LinkSearchSheet),
  matching: find.widgetWithText(ListTile, name),
);

/// Opens the search sheet, types [query] and picks [name].
Future<void> _pickDriver(
  WidgetTester tester,
  String name, {
  String query = '',
}) async {
  await tester.tap(_driver);
  await _animateOverlay(tester);
  if (query.isNotEmpty) {
    await tester.enterText(
      find.descendant(
        of: find.byType(LinkSearchSheet),
        matching: find.byType(TextField),
      ),
      query,
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }
  await tester.tap(_driverRow(name));
  await _animateOverlay(tester);
}

final _reason = _dropdown('pos_delivery_reason');

Finder _action(WorkflowAction action) => find.byWidgetPredicate(
  (widget) => widget is AsyncFilledButton && widget.label == action.label,
);

Finder _actionButton(WorkflowAction action) => find.descendant(
  of: _action(action),
  matching: find.byWidgetPredicate((widget) => widget is FilledButton),
);

Finder _actionSpinner(WorkflowAction action) => find.descendant(
  of: _action(action),
  matching: find.byType(CircularProgressIndicator),
);

final _confirm = find.widgetWithText(FilledButton, 'Confirm');

Future<void> _animateOverlay(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump();
}

double _contrast(Color a, Color b) {
  final aLuminance = a.computeLuminance();
  final bLuminance = b.computeLuminance();
  return aLuminance > bLuminance
      ? (aLuminance + 0.05) / (bLuminance + 0.05)
      : (bLuminance + 0.05) / (aLuminance + 0.05);
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<ApiProvider>(_UnusedApiProvider(), permanent: true);
  });
  tearDown(Get.reset);

  Future<PosUploadFormController> pumpForm(
    WidgetTester tester,
    _DeliveryProvider provider, {
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scheme = AppScheme.of(brightness);
    final theme = ThemeData(
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: scheme.primary,
            brightness: brightness,
          ).copyWith(
            primary: scheme.primary,
            onPrimary: scheme.onPrimary,
            surface: scheme.fg,
            onSurface: scheme.text,
          ),
    );

    await tester.pumpWidget(
      GetMaterialApp(
        theme: theme,
        home: const Scaffold(),
        getPages: [
          GetPage(
            name: '/pos-upload-form',
            page: () => const PosUploadFormScreen(),
            binding: PosUploadFormBinding(),
          ),
        ],
      ),
    );

    Get.put<PosUploadProvider>(provider);
    Get.lazyPut<PosUploadFormController>(_OfflineFormController.new);
    Get.toNamed<void>(
      '/pos-upload-form',
      arguments: {'name': 'PU-0001', 'mode': 'edit'},
    );
    await tester.pumpAndSettle();
    return Get.find<PosUploadFormController>();
  }

  testWidgets('a delivery write refreshes the paged POS list on return', (
    tester,
  ) async {
    final action = _outForDelivery;
    final provider = _PagedDeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [action];
    Get.put<PosUploadProvider>(provider);
    Get.put<CustomerProvider>(_EmptyCustomerProvider());
    final list = Get.put(PosUploadController());
    Get.lazyPut<PosUploadFormController>(_OfflineFormController.new);

    await tester.pumpWidget(
      GetMaterialApp(
        home: const PosUploadScreen(),
        getPages: [
          GetPage(
            name: AppRoutes.POS_UPLOAD_FORM,
            page: () => const PosUploadFormScreen(),
            binding: PosUploadFormBinding(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    list.applyFilters({'customer': 'CUST-A'});
    list.setSort('date', 'asc');
    await tester.pumpAndSettle();
    await list.fetchPosUploads(isLoadMore: true);
    expect(list.posUploads, hasLength(40));
    final previousRevision = list.posUploads.first.modified;

    final row = find.widgetWithText(
      ListTile,
      _PagedDeliveryProvider.uploadName,
    );
    Finder rowStatus(String status) => find.descendant(
      of: row,
      matching: find.widgetWithText(StatusPill, status),
    );
    expect(rowStatus('To Deliver'), findsOneWidget);
    await tester.tap(find.text(_PagedDeliveryProvider.uploadName));
    await tester.pumpAndSettle();
    await tester.tap(_action(action));
    await _animateOverlay(tester);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(rowStatus('Out for Delivery'), findsOneWidget);
    expect(rowStatus('To Deliver'), findsNothing);
    expect(list.posUploads.first.modified, isNot(previousRevision));
    expect(list.posUploads, hasLength(40));
    final refresh = provider.listRequests.last;
    expect(refresh.limit, 40);
    expect(refresh.start, 0);
    expect(refresh.filters, {'customer': 'CUST-A'});
    expect(refresh.orderBy, 'date asc');

    await list.fetchPosUploads(isLoadMore: true);
    expect(provider.listRequests.last.start, 40);
    expect(list.posUploads, hasLength(41));
  });

  testWidgets('failed action discovery leaves status read-only with a retry', (
    tester,
  ) async {
    final provider = _DeliveryProvider()
      ..status = 'Pending'
      ..discoveryFails = true
      ..actions = [_outForDelivery];
    final controller = await pumpForm(tester, provider);

    expect(_action(_outForDelivery), findsNothing);
    expect(controller.canWriteStatus.value, isTrue);
    expect(controller.canEditStatus, isFalse);
    await tester.tap(find.widgetWithText(Tab, 'Details'));
    await tester.pumpAndSettle();
    final statusDropdown = find.byType(DropdownButton<String>);
    expect(
      tester.widget<DropdownButton<String>>(statusDropdown).onChanged,
      isNull,
    );

    provider.discoveryFails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(_action(_outForDelivery), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(provider.applied, isEmpty);
  });

  testWidgets('Return preselects the driver and requires a selected reason', (
    tester,
  ) async {
    final provider = _DeliveryProvider();
    await pumpForm(tester, provider);

    await tester.tap(_action(_deliveryReturn));
    await _animateOverlay(tester);
    expect(_driverShown(tester), 'Driver One');
    expect(tester.widget<FilledButton>(_confirm).onPressed, isNull);

    await _pickDriver(tester, 'Driver Two');
    expect(_driverShown(tester), 'Driver Two');
    expect(tester.widget<FilledButton>(_confirm).onPressed, isNull);

    await tester.tap(_reason);
    await _animateOverlay(tester);
    await tester.tap(find.text('Rejected').last);
    await _animateOverlay(tester);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    final (action, selection) = provider.applied.single;
    expect(action, _deliveryReturn);
    expect(selection['pos_delivery_driver'], 'DRV-2');
    expect(selection['pos_delivery_reason'], 'Rejected');
  });

  testWidgets('Driver is a Link field with a searchable sheet', (tester) async {
    final provider = _DeliveryProvider();
    await pumpForm(tester, provider);

    await tester.ensureVisible(_action(_delivered));
    await tester.tap(_action(_delivered));
    await _animateOverlay(tester);
    await tester.tap(_driver);
    await _animateOverlay(tester);
    expect(
      find.descendant(
        of: find.byType(LinkSearchSheet),
        matching: find.text('Select Driver'),
      ),
      findsOneWidget,
    );
    // The name first, its ID below.
    expect(_driverRow('Driver One'), findsOneWidget);
    expect(_driverRow('DRV-1'), findsOneWidget);
    final search = find.descendant(
      of: find.byType(LinkSearchSheet),
      matching: find.byType(TextField),
    );
    for (final (query, found) in [
      ('two', true),
      ('drv-2', true),
      ('nobody', false),
    ]) {
      await tester.enterText(search, query);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(_driverRow('Driver One'), findsNothing);
      expect(_driverRow('Driver Two'), found ? findsOneWidget : findsNothing);
      expect(find.text('No matches'), found ? findsNothing : findsOneWidget);
    }

    // Leaving the search keeps the driver.
    Navigator.of(tester.element(search)).pop();
    await _animateOverlay(tester);
    expect(_driverShown(tester), 'Driver One');

    await _pickDriver(tester, 'Driver Two', query: 'two');
    expect(_driverShown(tester), 'Driver Two');
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(provider.applied.single.$2['pos_delivery_driver'], 'DRV-2');
  });

  testWidgets('the driver search stays below the status bar with a keyboard', (
    tester,
  ) async {
    await pumpForm(tester, _DeliveryProvider());
    tester.view.padding = const FakeViewPadding(top: 90);
    tester.view.viewInsets = FakeViewPadding(
      bottom: tester.view.physicalSize.height * 0.45,
    );
    addTearDown(tester.view.reset);

    await tester.ensureVisible(_action(_delivered));
    await tester.tap(_action(_delivered));
    await _animateOverlay(tester);
    await tester.tap(_driver);
    await _animateOverlay(tester);
    final title = find.descendant(
      of: find.byType(LinkSearchSheet),
      matching: find.text('Select Driver'),
    );
    expect(
      tester.getTopLeft(title).dy,
      greaterThanOrEqualTo(90 / tester.view.devicePixelRatio),
    );
  });

  testWidgets('dismissing a driver sheet sends no action', (tester) async {
    final provider = _DeliveryProvider();
    final controller = await pumpForm(tester, provider);

    await tester.ensureVisible(_action(_delivered));
    await tester.tap(_action(_delivered));
    await _animateOverlay(tester);
    expect(_driver, findsOneWidget);
    expect(_reason, findsNothing);
    expect(tester.widget<FilledButton>(_confirm).onPressed, isNotNull);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(provider.applied, isEmpty);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('Revert to Pending confirms without asking for a driver', (
    tester,
  ) async {
    final action = _revertToPending;
    final provider = _DeliveryProvider()
      ..status = 'In Progress'
      ..actions = [action];
    await pumpForm(tester, provider);

    expect(
      find.descendant(of: _action(action), matching: find.byIcon(Icons.undo)),
      findsOneWidget,
    );
    await tester.tap(_action(action));
    await _animateOverlay(tester);
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.byType(DropdownButton<String>)),
      findsNothing,
    );
    expect(find.textContaining('goes back to Pending'), findsOneWidget);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(provider.driverRequests, isEmpty);
    final (applied, selection) = provider.applied.single;
    expect(applied, action);
    expect(selection['pos_delivery_driver'], isNull);
    expect(selection['pos_delivery_reason'], isNull);
    expect(
      find.text('Revert to Pending recorded: now Pending'),
      findsOneWidget,
    );
  });

  testWidgets('cancelling Revert to Pending sends nothing', (tester) async {
    final action = _revertToPending;
    final provider = _DeliveryProvider()
      ..status = 'In Progress'
      ..actions = [action];
    final controller = await pumpForm(tester, provider);

    await tester.tap(_action(action));
    await _animateOverlay(tester);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(provider.applied, isEmpty);
    expect(provider.driverRequests, isEmpty);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('Complete confirms without asking for a driver', (tester) async {
    final action = _complete;
    final provider = _DeliveryProvider()
      ..status = 'Delivered'
      ..actions = [action];
    await pumpForm(tester, provider);

    expect(
      find.descendant(
        of: _action(action),
        matching: find.byIcon(Icons.task_alt),
      ),
      findsOneWidget,
    );
    await tester.tap(_action(action));
    await _animateOverlay(tester);
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.byType(DropdownButton<String>)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.textContaining('closed as Completed'),
      ),
      findsOneWidget,
    );
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(provider.driverRequests, isEmpty);
    final (applied, selection) = provider.applied.single;
    expect(applied, action);
    expect(selection['pos_delivery_driver'], isNull);
    expect(selection['pos_delivery_reason'], isNull);
    expect(provider.status, 'Completed');
    expect(find.text('Complete recorded: now Completed'), findsOneWidget);
  });

  testWidgets('cancelling Complete sends nothing', (tester) async {
    final action = _complete;
    final provider = _DeliveryProvider()
      ..status = 'Delivered'
      ..actions = [action];
    final controller = await pumpForm(tester, provider);

    await tester.tap(_action(action));
    await _animateOverlay(tester);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(provider.applied, isEmpty);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  Finder pickUpField() =>
      find.byKey(const ValueKey('workflow-input-pos_delivery_collected_by'));

  testWidgets('Pick up sits next to Out for Delivery and records the name', (
    tester,
  ) async {
    final provider = _DeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [_outForDelivery, _pickUp];
    await pumpForm(tester, provider);

    expect(_action(_outForDelivery), findsOneWidget);
    expect(
      find.descendant(
        of: _action(_pickUp),
        matching: find.byIcon(Icons.storefront_outlined),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(_action(_pickUp));
    await tester.pumpAndSettle();
    await tester.tap(_action(_pickUp));
    await _animateOverlay(tester);
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.byType(DropdownButton<String>)),
      findsNothing,
    );
    expect(find.textContaining('no driver is recorded'), findsOneWidget);
    expect(tester.widget<TextField>(pickUpField()).maxLength, 140);
    await tester.enterText(pickUpField(), '  Ali   Khan ');
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(provider.driverRequests, isEmpty);
    final (applied, selection) = provider.applied.single;
    expect(applied, _pickUp);
    expect(selection['pos_delivery_collected_by'], 'Ali Khan');
    expect(selection['pos_delivery_driver'], isNull);
    expect(selection['pos_delivery_reason'], isNull);
    expect(provider.status, 'Delivered');
    expect(find.text('Pick up recorded: now Delivered'), findsOneWidget);
  });

  testWidgets('Pick up without a name sends no Collected by', (tester) async {
    final provider = _DeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [_pickUp];
    await pumpForm(tester, provider);

    await tester.tap(_action(_pickUp));
    await _animateOverlay(tester);
    await tester.enterText(pickUpField(), '   ');
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    final (applied, selection) = provider.applied.single;
    expect(applied, _pickUp);
    expect(selection['pos_delivery_collected_by'], isNull);
  });

  testWidgets('cancelling Pick up sends nothing', (tester) async {
    final provider = _DeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [_pickUp];
    final controller = await pumpForm(tester, provider);

    await tester.tap(_action(_pickUp));
    await _animateOverlay(tester);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(provider.applied, isEmpty);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('a server without the Pick up transition shows no Pick up', (
    tester,
  ) async {
    final provider = _DeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [_outForDelivery];
    await pumpForm(tester, provider);

    expect(_action(_outForDelivery), findsOneWidget);
    expect(_action(_pickUp), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('Pick up sheet is readable in ${brightness.name} mode', (
      tester,
    ) async {
      final provider = _DeliveryProvider()
        ..status = 'To Deliver'
        ..actions = [_pickUp];
      await pumpForm(tester, provider, brightness: brightness);
      final scheme = AppScheme.of(brightness);

      await tester.tap(_action(_pickUp));
      await _animateOverlay(tester);
      final sheet = find.byType(BottomSheet);
      final sheetFill = tester.widget<BottomSheet>(sheet).backgroundColor!;
      expect(sheetFill, scheme.fg);
      final title = tester.widget<Text>(
        find.descendant(of: sheet, matching: find.text('Pick up')),
      );
      expect(
        _contrast(title.style!.color!, sheetFill),
        greaterThanOrEqualTo(4.5),
      );
      final field = tester.widget<TextField>(pickUpField());
      final fill = field.decoration!.fillColor!;
      expect(
        _contrast(field.decoration!.labelStyle!.color!, fill),
        greaterThanOrEqualTo(4.5),
      );
      expect(_contrast(field.style!.color!, fill), greaterThanOrEqualTo(4.5));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });
  }

  for (final (action, from, to, copy, toast) in [
    (
      _undoDispatch,
      'Out for Delivery',
      'To Deliver',
      'goes back to To Deliver',
      'Undo Dispatch recorded: now To Deliver',
    ),
    (
      _undoDelivered,
      'Delivered',
      'Out for Delivery',
      'goes back to Out for Delivery',
      'Undo Delivered recorded: now Out for Delivery',
    ),
    (
      _undoPickUp,
      'Delivered',
      'To Deliver',
      'marked picked up by mistake',
      'Undo Pick up recorded: now To Deliver',
    ),
  ]) {
    testWidgets(
      '${action.label} from $from confirms silently without a driver',
      (tester) async {
        final provider = _DeliveryProvider()
          ..status = from
          ..actions = [action];
        await pumpForm(tester, provider);

        expect(
          find.descendant(
            of: _action(action),
            matching: find.byIcon(Icons.undo),
          ),
          findsOneWidget,
        );
        await tester.tap(_action(action));
        await _animateOverlay(tester);
        final sheet = find.byType(BottomSheet);
        expect(sheet, findsOneWidget);
        expect(
          find.descendant(
            of: sheet,
            matching: find.byType(DropdownButton<String>),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: sheet, matching: find.textContaining(copy)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.textContaining('No alert is sent.'),
          ),
          findsOneWidget,
        );
        await tester.tap(_confirm);
        await tester.pumpAndSettle();

        expect(provider.driverRequests, isEmpty);
        final (applied, selection) = provider.applied.single;
        expect(applied, action);
        expect(selection['pos_delivery_driver'], isNull);
        expect(selection['pos_delivery_reason'], isNull);
        expect(provider.status, to);
        expect(find.text(toast), findsOneWidget);
      },
    );
  }

  testWidgets('the app shows every action the server offers, as offered', (
    tester,
  ) async {
    // Which actions apply in which state is the workflow's business: the
    // app neither adds nor drops any.
    final provider = _DeliveryProvider()
      ..status = 'Out for Delivery'
      ..actions = [_revertToPending, _undoDispatch];
    final controller = await pumpForm(tester, provider);

    expect(controller.deliveryActions, [_revertToPending, _undoDispatch]);
    expect(_action(_revertToPending), findsOneWidget);
    expect(_action(_undoDispatch), findsOneWidget);
  });

  testWidgets('an action the app has never seen confirms and applies', (
    tester,
  ) async {
    // Added on the server with no description at all: no inputs, no help,
    // no icon. It still works, with a plain arrow and a generic confirm.
    final hold = _transition('Put on Hold', 'On Hold');
    final provider = _DeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [hold];
    await pumpForm(tester, provider);

    expect(
      find.descendant(
        of: _action(hold),
        matching: find.byIcon(Icons.arrow_forward),
      ),
      findsOneWidget,
    );
    await tester.tap(_action(hold));
    await _animateOverlay(tester);
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('It moves to On Hold.')),
      findsOneWidget,
    );
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(provider.driverRequests, isEmpty);
    final (applied, values) = provider.applied.single;
    expect(applied, hold);
    expect(values, isEmpty);
    expect(find.text('Put on Hold recorded: now On Hold'), findsOneWidget);
  });

  testWidgets('a new action with a text input sends what was typed', (
    tester,
  ) async {
    final note = _transition(
      'Hand to Courier',
      'Out for Delivery',
      inputs: [
        {
          'fieldname': 'courier_reference',
          'label': 'Courier reference',
          'fieldtype': 'Data',
          'reqd': 1,
        },
      ],
      help: 'A courier takes the goods.',
    );
    final provider = _DeliveryProvider()
      ..status = 'To Deliver'
      ..actions = [note];
    await pumpForm(tester, provider);

    await tester.tap(_action(note));
    await _animateOverlay(tester);
    expect(tester.widget<FilledButton>(_confirm).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('workflow-input-courier_reference')),
      ' AWB  123 ',
    );
    await tester.pump();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(provider.applied.single.$2, {'courier_reference': 'AWB 123'});
  });

  testWidgets('an input this app cannot draw blocks the action with a hint', (
    tester,
  ) async {
    final photo = _transition(
      'Proof of Delivery',
      'Delivered',
      inputs: [
        {'fieldname': 'pod', 'label': 'Photo', 'fieldtype': 'Attach Image'},
      ],
    );
    final provider = _DeliveryProvider()
      ..status = 'Out for Delivery'
      ..actions = [photo];
    final controller = await pumpForm(tester, provider);

    expect(_action(photo), findsOneWidget);
    await tester.tap(_action(photo));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.textContaining('Update the app to use it.'), findsOneWidget);
    expect(provider.applied, isEmpty);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('cancelling Undo Delivered sends nothing', (tester) async {
    final action = _undoDelivered;
    final provider = _DeliveryProvider()
      ..status = 'Delivered'
      ..actions = [action];
    final controller = await pumpForm(tester, provider);

    await tester.tap(_action(action));
    await _animateOverlay(tester);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(provider.applied, isEmpty);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('the Cancel action is not confused with leaving its sheet', (
    tester,
  ) async {
    final action = _transition('Cancel', 'Cancelled', icon: 'close');
    final provider = _DeliveryProvider()
      ..status = 'Pending'
      ..actions = [action];
    await pumpForm(tester, provider);

    await tester.tap(_action(action));
    await _animateOverlay(tester);
    final sheet = find.byType(BottomSheet);
    // The title only; the button that leaves the sheet says Close.
    expect(
      find.descendant(of: sheet, matching: find.text('Cancel')),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();

    expect(sheet, findsNothing);
    expect(provider.applied, isEmpty);
  });

  for (final revisionChanged in [false, true]) {
    testWidgets(
      revisionChanged
          ? 'a changed revision is validated by the server after confirmation'
          : 'the driver sheet can confirm after a same-revision reload',
      (tester) async {
        final action = _outForDelivery;
        const changedMessage =
            'This POS Upload changed. Reload it and use Actions again.';
        final provider = _DeliveryProvider()
          ..status = 'To Deliver'
          ..actions = [action];
        final controller = await pumpForm(tester, provider);
        final originalRevision = provider.modified;

        await tester.tap(_action(action));
        await _animateOverlay(tester);
        await _pickDriver(tester, 'Driver Two');

        if (revisionChanged) {
          provider.modified = '2026-11-25 19:20:12.654321';
          provider.applyError = _applyFailure(
            417,
            _serverMessage(changedMessage),
          );
        }
        await controller.fetchPosUpload();
        await _animateOverlay(tester);
        expect(controller.posUpload.value?.modified, provider.modified);
        expect(find.byType(BottomSheet), findsOneWidget);

        await tester.tap(_confirm);
        await tester.pumpAndSettle();

        expect(provider.appliedRevisions, [originalRevision]);
        expect(provider.applied.single.$1, action);
        expect(provider.applied.single.$2['pos_delivery_driver'], 'DRV-2');
        final notice = revisionChanged
            ? '$changedMessage Try again.'
            : 'Out for Delivery recorded';
        expect(find.text(notice), findsOneWidget);
        expect(controller.deliveryActionBusy.value, isFalse);
      },
    );
  }

  testWidgets('a 417 validation failure shows the server message', (
    tester,
  ) async {
    const message = 'Select an active Driver.';
    final provider = _DeliveryProvider()
      ..applyError = _applyFailure(417, _serverMessage(message));
    final controller = await pumpForm(tester, provider);

    await controller.runDeliveryAction(_delivered, _selectDriver);
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    expect(provider.documentReads, 1);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  for (final (label, error, notice) in [
    (
      'stale revision',
      _applyFailure(
        417,
        _serverMessage(
          'This POS Upload changed. Reload it and use Actions again.',
        ),
      ),
      'This POS Upload changed. Reload it and use Actions again. Try again.',
    ),
    (
      'deadlock',
      _applyFailure(500, {'exc_type': 'QueryDeadlockError'}),
      'The POS Upload was being updated. Try the action again.',
    ),
  ]) {
    testWidgets('a $label refreshes the form and offers a retry', (
      tester,
    ) async {
      final provider = _DeliveryProvider()..applyError = error;
      final controller = await pumpForm(tester, provider);
      provider.status = 'To Deliver';
      provider.actions = [_outForDelivery];

      await controller.runDeliveryAction(_delivered, _selectDriver);
      await tester.pumpAndSettle();

      expect(find.text(notice), findsOneWidget);
      expect(controller.posUpload.value?.status, 'To Deliver');
      expect(controller.deliveryActions, [_outForDelivery]);
      expect(provider.documentReads, 2);
      expect(provider.actionReads, 2);
      expect(provider.auditReads, 2);
    });
  }

  testWidgets('an apply reply after reload cannot replace the current POS', (
    tester,
  ) async {
    final pending = Completer<PosUpload>();
    final provider = _DeliveryProvider()..pendingApply = pending;
    final controller = await pumpForm(tester, provider);

    final applying = controller.runDeliveryAction(_delivered, _selectDriver);
    await tester.pump();
    expect(provider.applied, hasLength(1));
    provider.status = 'To Deliver';
    provider.actions = [_outForDelivery];
    await controller.reloadDocument();
    pending.complete(
      PosUpload.fromJson({'name': controller.name, 'status': 'Delivered'}),
    );
    await applying;
    await tester.pumpAndSettle();

    expect(controller.posUpload.value?.status, 'To Deliver');
    expect(controller.deliveryActions, [_outForDelivery]);
    expect(provider.documentReads, 2);
    expect(find.textContaining(' recorded'), findsNothing);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('an apply reply after navigating away is ignored', (
    tester,
  ) async {
    final pending = Completer<PosUpload>();
    final provider = _DeliveryProvider()
      ..pendingApply = pending
      ..actions = [_delivered];
    final controller = await pumpForm(tester, provider);
    await tester.tap(_action(_delivered));
    await _animateOverlay(tester);
    await tester.tap(_confirm);
    await _animateOverlay(tester);
    expect(provider.applied, hasLength(1));

    Get.to<void>(() => const Scaffold(body: Text('Another screen')));
    await _animateOverlay(tester);
    expect(find.text('Another screen'), findsOneWidget);
    pending.complete(
      PosUpload.fromJson({'name': controller.name, 'status': 'Delivered'}),
    );
    await tester.pumpAndSettle();

    expect(controller.posUpload.value?.status, 'Out for Delivery');
    expect(provider.documentReads, 1);
    expect(find.textContaining(' recorded'), findsNothing);
    expect(controller.deliveryActionBusy.value, isFalse);
  });

  testWidgets('only the confirmed action spins and taps share one guard', (
    tester,
  ) async {
    final pending = Completer<PosUpload>();
    final provider = _DeliveryProvider()
      ..pendingDrivers = Completer<WorkflowInputOptions>()
      ..pendingApply = pending;
    final controller = await pumpForm(tester, provider);
    final action = _delivered;
    final other = _deliveryReturn;

    // Invoke both controls before their disabled state can repaint.
    final sendSelected = tester.widget<FilledButton>(_actionButton(action));
    final sendOther = tester.widget<FilledButton>(_actionButton(other));
    sendSelected.onPressed!();
    sendOther.onPressed!();
    expect(provider.driverRequests, [action]);
    provider.pendingDrivers!.complete(_DeliveryProvider.driverOptions);
    await _animateOverlay(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(provider.applied, isEmpty);
    for (final headerAction in [action, other]) {
      expect(_actionSpinner(headerAction), findsNothing);
      expect(
        tester.widget<FilledButton>(_actionButton(headerAction)).onPressed,
        isNull,
      );
    }

    await tester.tap(_confirm);
    await _animateOverlay(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(_actionSpinner(action), findsOneWidget);
    expect(_actionSpinner(other), findsNothing);
    for (final headerAction in [action, other]) {
      expect(
        tester.widget<FilledButton>(_actionButton(headerAction)).onPressed,
        isNull,
      );
    }
    expect(
      tester.widget<CircularProgressIndicator>(_actionSpinner(action)).color,
      AppScheme.light.onPrimary,
    );
    sendOther.onPressed!();
    expect(provider.driverRequests, [action]);
    expect(provider.applied.single.$1, action);

    pending.completeError(_applyFailure(417, _serverMessage('Try again.')));
    await tester.pump();
    await tester.pump();
    expect(controller.deliveryActionBusy.value, isFalse);
    for (final headerAction in [action, other]) {
      expect(_actionSpinner(headerAction), findsNothing);
      expect(
        tester.widget<FilledButton>(_actionButton(headerAction)).onPressed,
        isNotNull,
      );
    }
    await tester.pumpAndSettle();
  });

  for (final brightness in Brightness.values) {
    testWidgets('card and sheet use readable ${brightness.name} colors', (
      tester,
    ) async {
      final pending = Completer<PosUpload>();
      final provider = _DeliveryProvider()..pendingApply = pending;
      await pumpForm(tester, provider, brightness: brightness);
      final action = _deliveryReturn;
      final scheme = AppScheme.of(brightness);
      final buttonStyle = tester
          .widget<FilledButton>(_actionButton(action))
          .style!;
      final enabledFill = buttonStyle.backgroundColor!.resolve({})!;
      final enabledInk = buttonStyle.foregroundColor!.resolve({})!;
      expect(_contrast(enabledFill, enabledInk), greaterThanOrEqualTo(4.5));

      await tester.tap(_action(action));
      await _animateOverlay(tester);
      expect(_actionSpinner(action), findsNothing);
      expect(_actionSpinner(_delivered), findsNothing);

      final sheet = find.byType(BottomSheet);
      final sheetFill = tester.widget<BottomSheet>(sheet).backgroundColor!;
      expect(sheetFill, scheme.fg);
      final title = tester.widget<Text>(
        find.descendant(of: sheet, matching: find.text(action.label)),
      );
      expect(
        _contrast(title.style!.color!, sheetFill),
        greaterThanOrEqualTo(4.5),
      );
      final driverText = tester.widget<EditableText>(
        find.descendant(of: _driver, matching: find.byType(EditableText)),
      );
      final driverFill =
          tester
              .widget<InputDecorator>(
                find.descendant(
                  of: _driver,
                  matching: find.byType(InputDecorator),
                ),
              )
              .decoration
              .fillColor ??
          sheetFill;
      expect(
        _contrast(driverText.style.color!, driverFill),
        greaterThanOrEqualTo(4.5),
      );

      await tester.tap(_reason);
      await _animateOverlay(tester);
      await tester.tap(find.text('Rejected').last);
      await _animateOverlay(tester);
      await tester.tap(_confirm);
      await _animateOverlay(tester);
      final spinner = tester.widget<CircularProgressIndicator>(
        _actionSpinner(action),
      );
      expect(
        _contrast(
          spinner.color!,
          buttonStyle.backgroundColor!.resolve({WidgetState.disabled})!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(_actionSpinner(_delivered), findsNothing);

      provider.status = 'To Deliver';
      provider.actions = [_outForDelivery];
      pending.complete(PosUpload.fromJson(provider._pos('PU-0001')));
      await tester.pumpAndSettle();
    });
  }
}
