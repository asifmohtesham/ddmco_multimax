import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_list_controller.dart';

class CrmLeadController extends CrmListController<CrmLead> {
  @override
  String get doctype => CrmProvider.lead;

  @override
  String get formRoute => AppRoutes.CRM_LEAD_FORM;

  @override
  List<String> get listFields => const [
    'name',
    'lead_name',
    'first_name',
    'organization',
    'status',
    'email',
    'mobile_no',
    'phone',
    'lead_owner',
    'converted',
    'modified',
  ];

  @override
  List<String> get searchFields => const [
    'lead_name',
    'organization',
    'mobile_no',
    'email',
  ];

  @override
  Map<String, String> get sortOptions => const {
    'Last updated': 'modified desc',
    'Newest first': 'creation desc',
    'Name': 'lead_name asc',
  };

  /// A converted lead lives on as its deal.
  @override
  Map<String, dynamic> get fixedFilters => const {'converted': 0};

  @override
  bool belongs(CrmLead row) => !row.converted;

  @override
  CrmLead parse(Map<String, dynamic> json) => CrmLead.fromJson(json);

  @override
  String nameOf(CrmLead row) => row.name;

  @override
  (String, List<String>) summaryOf(CrmLead row) =>
      (row.title, [row.organization, row.phoneNumber, row.status]);
}
