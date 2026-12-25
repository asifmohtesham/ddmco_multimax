import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/crm_activity.dart';
import 'package:multimax/app/data/models/crm_deal.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/data/models/user_model.dart';
import 'package:multimax/app/data/providers/api_provider.dart';

/// Every request of the CRM module, to the Frappe CRM app's own DocTypes and
/// methods. Errors are left to the caller.
class CrmProvider {
  /// Every CRM route calls this, because each can be opened directly. `fenix`
  /// lets a form that replaced the route which registered it still find it.
  static void register() {
    if (Get.isRegistered<CrmProvider>()) return;
    Get.lazyPut(() => CrmProvider(), fenix: true);
  }

  final ApiProvider _api = Get.find<ApiProvider>();
  final _statuses = <String, List<CrmStatus>>{};

  static const lead = 'CRM Lead';
  static const deal = 'CRM Deal';
  static const task = 'CRM Task';
  static const note = 'FCRM Note';
  static const callLog = 'CRM Call Log';

  Future<Response> list(
    String doctype, {
    required List<String> fields,
    int limit = 20,
    int limitStart = 0,
    Map<String, dynamic>? filters,
    Map<String, dynamic>? orFilters,
    String orderBy = 'modified desc',
  }) => _api.getDocumentList(
    doctype,
    fields: fields,
    limit: limit,
    limitStart: limitStart,
    filters: filters,
    orFilters: orFilters,
    orderBy: orderBy,
  );

  Future<Response> get(String doctype, String name) =>
      _api.getDocument(doctype, name);

  Future<Response> create(String doctype, Map<String, dynamic> data) =>
      _api.createDocument(doctype, data);

  Future<Response> update(
    String doctype,
    String name,
    Map<String, dynamic> data,
  ) => _api.updateDocument(doctype, name, data);

  Future<Response> delete(String doctype, String name) =>
      _api.deleteDocument(doctype, name);

  /// Closes [task], or opens it again as it was. Only the status is sent, so
  /// nobody's other change is overwritten and no version is needed.
  Future<Response> setTaskStatus(CrmTask task, {required bool done}) =>
      update(CrmProvider.task, task.name, {
        'status': done
            ? 'Done'
            : task.isClosed
            ? 'Todo'
            : task.status,
      });

  /// The customers [tasks] are about, by record code. One that cannot be read
  /// is left out, so its code can be shown instead.
  Future<Map<String, String>> customerNames(Iterable<CrmTask> tasks) async {
    final names = <String, String>{};
    Future<void> read(
      String doctype,
      List<String> fields,
      String Function(Map<String, dynamic>) titleOf,
    ) async {
      final codes = {
        for (final task in tasks)
          if (task.hasReference && task.referenceDoctype == doctype)
            task.referenceDocname,
      }.toList();
      // The codes travel in the address, which has a length limit.
      for (var start = 0; start < codes.length; start += 50) {
        try {
          final response = await list(
            doctype,
            fields: fields,
            limit: 0,
            filters: {
              'name': ['in', codes.skip(start).take(50).toList()],
            },
          );
          for (final row in crmRows(_data(response))) {
            names[crmText(row['name'])] = titleOf(row);
          }
        } catch (_) {
          // The tasks are of use without the names.
          return;
        }
      }
    }

    await Future.wait([
      read(lead, const [
        'name',
        'lead_name',
        'first_name',
        'organization',
      ], (row) => CrmLead.fromJson(row).title),
      read(deal, const [
        'name',
        'organization',
        'organization_name',
        'lead_name',
        'first_name',
        'last_name',
      ], (row) => CrmDeal.fromJson(row).title),
    ]);
    return names;
  }

  /// The stages of [doctype], in the order set in Desk.
  Future<List<CrmStatus>> statuses(String doctype) async {
    final known = _statuses[doctype];
    if (known != null) return known;
    final response = await list(
      '$doctype Status',
      fields: const ['name', 'color', 'type', 'position'],
      limit: 0,
      orderBy: 'position asc',
    );
    return _statuses[doctype] = crmRows(
      _data(response),
    ).map(CrmStatus.fromJson).toList();
  }

  Future<List<String>> lostReasons() async {
    final response = await list(
      'CRM Lost Reason',
      fields: const ['name'],
      limit: 0,
      orderBy: 'name asc',
    );
    return [for (final row in crmRows(_data(response))) crmText(row['name'])];
  }

  Future<CrmTimeline> timeline(String name) async => CrmTimeline.fromMessage(
    _message(
      await _api.callMethod(
        'crm.api.activities.get_activities',
        params: {'name': name},
      ),
    ),
  );

  /// The deal made from [lead], or the one it already became. Older versions
  /// make a second deal unless told to return the existing one.
  Future<String> convertToDeal(String lead) async => crmText(
    _message(
      await _api.callMethodPost(
        'crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal',
        params: {'lead': lead, 'if_converted': 'Return Existing'},
      ),
    ),
  );

  /// The deal [lead] became, or blank when the user cannot see one.
  Future<String> dealOf(String lead) async {
    final response = await list(
      deal,
      fields: const ['name'],
      limit: 1,
      filters: {'lead': lead},
    );
    final rows = crmRows(_data(response));
    return rows.isEmpty ? '' : crmText(rows.first['name']);
  }

  /// Creates a deal with its organisation and contact; returns its name. The
  /// server declares `doc` as a dict, so the body must be JSON.
  Future<String> createDeal(Map<String, dynamic> doc) async => crmText(
    _message(
      await _api.callMethodPost(
        'crm.fcrm.doctype.crm_deal.crm_deal.create_deal',
        params: {'doc': doc},
        jsonBody: true,
      ),
    ),
  );

  /// The people a record can be given to: those with a CRM role.
  Future<List<User>> crmUsers() async {
    final message = _message(
      await _api.callMethod('crm.api.session.get_users'),
    );
    final rows = message is List && message.length > 1 ? message[1] : null;
    return [
      for (final row in crmRows(rows))
        // Roles come as plain names here, which User.fromJson does not read.
        User.fromJson(row..remove('roles')),
    ];
  }

  /// The signed-in user's own mobile number, or blank.
  Future<String> mobileOf(String user) async {
    final response = await get('User', user);
    final data = _data(response);
    return data is Map ? crmText(data['mobile_no']) : '';
  }

  static Object? _data(Response response) =>
      response.data is Map ? response.data['data'] : null;
  static Object? _message(Response response) =>
      response.data is Map ? response.data['message'] : null;
}
