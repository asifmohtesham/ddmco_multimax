import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';

typedef _Call = ({String method, Map<String, dynamic>? params, bool json});

class _Api extends ApiProvider {
  final posts = <_Call>[];
  final gets = <_Call>[];
  final lists = <({String doctype, List<String>? fields, String orderBy})>[];
  Object? message;
  List<Map<String, dynamic>> rows = [];
  bool fail = false;

  Response _reply(Object? data) {
    if (fail) throw DioException(requestOptions: RequestOptions());
    return Response(
        requestOptions: RequestOptions(), statusCode: 200, data: data);
  }

  @override
  Future<Response> callMethod(String method,
      {Map<String, dynamic>? params}) async {
    gets.add((method: method, params: params, json: false));
    return _reply({'message': message});
  }

  @override
  Future<Response> callMethodPost(String method,
      {Map<String, dynamic>? params, bool jsonBody = false}) async {
    posts.add((method: method, params: params, json: jsonBody));
    return _reply({'message': message});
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
  }) async {
    lists.add((doctype: doctype, fields: fields, orderBy: orderBy));
    return _reply({'data': rows});
  }
}

void main() {
  late _Api api;
  late CrmProvider crm;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => r'C:\temp\test_cookies',
        );
    api = Get.put<ApiProvider>(_Api()) as _Api;
    crm = CrmProvider();
  });
  tearDown(Get.reset);

  test('converting twice can only ever give one deal', () async {
    api.message = 'CRM-DEAL-1';
    expect(await crm.convertToDeal('CRM-LEAD-1'), 'CRM-DEAL-1');
    expect(api.posts.single.method,
        'crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal');
    expect(api.posts.single.params,
        {'lead': 'CRM-LEAD-1', 'if_converted': 'Return Existing'});
  });

  test('a new deal is sent as JSON, which the server needs', () async {
    api.message = 'CRM-DEAL-2';
    expect(await crm.createDeal({'organization_name': 'Acme'}), 'CRM-DEAL-2');
    expect(api.posts.single.method,
        'crm.fcrm.doctype.crm_deal.crm_deal.create_deal');
    expect(api.posts.single.json, isTrue);
    expect(api.posts.single.params, {
      'doc': {'organization_name': 'Acme'},
    });
  });

  test('stages come in Desk order and are read once', () async {
    api.rows = [
      {'name': 'New', 'type': 'Open', 'color': 'gray', 'position': 1},
    ];
    expect((await crm.statuses('CRM Lead')).single.name, 'New');
    await crm.statuses('CRM Lead');
    expect(api.lists.single.doctype, 'CRM Lead Status');
    expect(api.lists.single.orderBy, 'position asc');
    await crm.statuses('CRM Deal');
    expect(api.lists.last.doctype, 'CRM Deal Status');
  });

  test('a failed stage request is tried again', () async {
    api.fail = true;
    await expectLater(crm.statuses('CRM Lead'), throwsA(isA<DioException>()));
    api
      ..fail = false
      ..rows = [
        {'name': 'New'},
      ];
    expect(await crm.statuses('CRM Lead'), hasLength(1));
  });

  test('only people who can use the CRM are offered', () async {
    // The roles arrive as plain text here, unlike on the User document.
    api.message = [
      [
        {'name': 'all@x', 'full_name': 'All'},
      ],
      [
        {
          'name': 'sara@x',
          'full_name': 'Sara',
          'email': 'sara@x',
          'roles': ['Sales User', 'All'],
        },
      ],
    ];
    expect((await crm.crmUsers()).map((u) => u.name), ['Sara']);
  });

  test('the timeline is asked for by record name', () async {
    api.message = [[], [], [], [], []];
    expect((await crm.timeline('CRM-LEAD-1')).activities, isEmpty);
    expect(api.gets.single.method, 'crm.api.activities.get_activities');
    expect(api.gets.single.params, {'name': 'CRM-LEAD-1'});
  });
}
