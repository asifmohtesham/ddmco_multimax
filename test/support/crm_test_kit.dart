import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/user_model.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_pages.dart';
import 'package:multimax/app/data/services/permission_service.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_layout.dart';
import 'package:multimax/main.dart' show buildAppTheme;

const kCrmMe = 'me@example.test';

class CrmRequest {
  CrmRequest(
    this.verb,
    this.target, {
    this.name = '',
    this.data = const {},
    this.filters,
    this.orFilters,
    this.fields,
    this.start = 0,
    this.orderBy = '',
  });

  /// list, get, create, update, delete or call.
  final String verb;

  /// The DocType, or the method for a call.
  final String target;
  final String name;
  final Map<String, dynamic> data;
  final Map<String, dynamic>? filters;
  final Map<String, dynamic>? orFilters;
  final List<String>? fields;
  final int start;
  final String orderBy;
}

DioException crmError(int? status, {String? message, String? exception}) =>
    DioException(
      requestOptions: RequestOptions(),
      type: status == null
          ? DioExceptionType.receiveTimeout
          : DioExceptionType.badResponse,
      response: status == null
          ? null
          : Response(
              requestOptions: RequestOptions(),
              statusCode: status,
              data: {
                'exception': ?exception,
                if (message != null)
                  '_server_messages': '["{\\"message\\": \\"$message\\"}"]',
              },
            ),
    );

/// An in-memory Frappe CRM. Tests run the real provider and controllers.
class FakeCrmApi extends ApiProvider {
  final requests = <CrmRequest>[];

  /// Rows by DocType. A list answers all of them; filters are only recorded.
  final docs = <String, List<Map<String, dynamic>>>{
    'CRM Lead Status': [
      {'name': 'New', 'type': 'Open', 'color': 'gray', 'position': 1},
      {'name': 'Contacted', 'type': 'Ongoing', 'color': 'orange', 'position': 2},
      {'name': 'Junk', 'type': 'Lost', 'color': 'purple', 'position': 3},
    ],
    'CRM Deal Status': [
      {'name': 'Qualification', 'type': 'Open', 'color': 'gray', 'position': 1},
      {'name': 'Negotiation', 'type': 'Ongoing', 'color': 'orange', 'position': 2},
      {'name': 'Won', 'type': 'Won', 'color': 'green', 'position': 3},
      {'name': 'Lost', 'type': 'Lost', 'color': 'red', 'position': 4},
    ],
    'CRM Lost Reason': [
      {'name': 'Other'},
      {'name': 'Pricing'},
    ],
  };

  /// Replies of whitelisted methods.
  final messages = <String, Object?>{
    'crm.api.session.get_users': [
      [],
      [
        {'name': kCrmMe, 'full_name': 'Me Myself', 'email': kCrmMe},
        {'name': 'sara@example.test', 'full_name': 'Sara', 'email': 'sara@example.test'},
      ],
    ],
    'crm.api.activities.get_activities': [[], [], [], [], []],
  };

  /// Runs before a request is answered: throw, wait or change [docs] here.
  Future<void> Function(CrmRequest request)? before;

  Iterable<CrmRequest> of(String verb, [String? target]) => requests.where(
    (r) => r.verb == verb && (target == null || r.target == target),
  );

  List<Map<String, dynamic>> rows(String doctype) =>
      docs.putIfAbsent(doctype, () => []);

  Map<String, dynamic> _find(String doctype, String name) =>
      rows(doctype).firstWhere(
        (d) => '${d['name']}' == name,
        orElse: () => throw crmError(404),
      );

  Future<Response> _answer(
    CrmRequest request,
    Map<String, dynamic> Function() body,
  ) async {
    requests.add(request);
    await before?.call(request);
    return Response(
      requestOptions: RequestOptions(),
      statusCode: 200,
      data: body(),
    );
  }

  @override
  Future<Response> getDocumentList(
    String doctype, {
    int limit = 20,
    int limitStart = 0,
    List<String>? fields,
    String? groupBy = '',
    Map<String, dynamic>? filters,
    List<List<dynamic>>? filterTuples,
    Map<String, dynamic>? orFilters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) => _answer(
    CrmRequest('list', doctype,
        filters: filters,
        orFilters: orFilters,
        fields: fields,
        start: limitStart,
        orderBy: orderBy),
    () => {
      'data': [
        for (final row in rows(doctype)
            .skip(limitStart)
            .take(limit == 0 ? 1 << 30 : limit))
          {...row},
      ],
    },
  );

  @override
  Future<Response> getDocument(String doctype, String name) => _answer(
    CrmRequest('get', doctype, name: name),
    () => {
      'data': {..._find(doctype, name)},
    },
  );

  @override
  Future<Response> createDocument(
    String doctype,
    Map<String, dynamic> data,
  ) => _answer(CrmRequest('create', doctype, data: {...data}), () {
    final doc = {'name': '$doctype-NEW', 'modified': '1', ...data};
    rows(doctype).add(doc);
    return {'data': doc};
  });

  @override
  Future<Response> updateDocument(
    String doctype,
    String name,
    Map<String, dynamic> data,
  ) => _answer(
    CrmRequest('update', doctype, name: name, data: {...data}),
    () {
      final doc = _find(doctype, name)
        ..addAll(data)
        ..['modified'] = 'later';
      return {'data': doc};
    },
  );

  @override
  Future<Response> deleteDocument(String doctype, String name) => _answer(
    CrmRequest('delete', doctype, name: name),
    () {
      rows(doctype).removeWhere((d) => '${d['name']}' == name);
      return {'message': 'ok'};
    },
  );

  @override
  Future<Response> callMethod(
    String method, {
    Map<String, dynamic>? params,
  }) => _answer(
    CrmRequest('call', method, data: {...?params}),
    () => {'message': messages[method]},
  );

  @override
  Future<Response> callMethodPost(
    String method, {
    Map<String, dynamic>? params,
    bool jsonBody = false,
  }) => callMethod(method, params: params);
}

class FakeCrmPermissions extends PermissionService {
  /// Permission types refused for every DocType.
  final denied = <String>{}.obs;

  @override
  bool? hasAccess(String doctype, {String permType = 'read'}) =>
      !denied.contains(permType);
}

/// Stands in for GetStorage, which needs a disk.
class _MemoryBox {
  final _values = <String, Object?>{};
  T? read<T>(String key) => _values[key] as T?;
  Future<void> write(String key, Object? value) async => _values[key] = value;
}

late FakeCrmApi crmApi;
late FakeCrmPermissions crmPermissions;

/// Call in `setUp`; pair with `tearDown(Get.reset)`.
void setUpCrm() {
  Get.testMode = true;
  TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => r'C:\temp\test_cookies',
      );
  crmApi = Get.put<ApiProvider>(FakeCrmApi()) as FakeCrmApi;
  Get.put(AuthenticationController()).currentUser.value = User(
    id: kCrmMe,
    name: 'Me Myself',
    email: kCrmMe,
    mobileNo: '+971500000001',
    roles: const ['Sales User'],
  );
  crmPermissions =
      Get.put<PermissionService>(FakeCrmPermissions()) as FakeCrmPermissions;
  Get.put(StorageService.withStorage(_MemoryBox()));
  CrmProvider.register();
  useLeadLayout(CrmLeadLayout.tabs);
}

/// Most lead tests were written for the tabs; the app starts with the call card.
void useLeadLayout(CrmLeadLayout layout) =>
    Get.find<StorageService>().saveCrmLeadLayout(kCrmMe, layout.name);

/// Starts the app on an empty page and opens [route] through its real page
/// and binding, so leaving it has somewhere to go.
///
/// Without [ownPadding] the page sees the margins of `tester.view`, which a
/// real keyboard changes while it opens.
Future<void> openCrm(
  WidgetTester tester,
  String route, {
  Map<String, dynamic>? arguments,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool settle = true,
  bool ownPadding = true,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(411, 900);
  addTearDown(tester.view.reset);
  final dark = brightness == Brightness.dark;
  await tester.pumpWidget(
    GetMaterialApp(
      theme: buildAppTheme(dark ? AppScheme.dark : AppScheme.light, brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          padding: ownPadding ? const EdgeInsets.only(bottom: 34) : null,
        ),
        child: child!,
      ),
      initialRoute: '/start',
      getPages: [
        GetPage(
          name: '/start',
          page: () => const Scaffold(body: Text('Start page')),
        ),
        ...AppPages.routes.where((page) => page.name.startsWith('/crm')),
      ],
    ),
  );
  await tester.pump();
  Get.toNamed(route, arguments: arguments);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }
}
