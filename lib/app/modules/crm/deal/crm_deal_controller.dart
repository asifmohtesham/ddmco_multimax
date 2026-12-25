import 'package:multimax/app/data/models/crm_deal.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_list_controller.dart';

class CrmDealController extends CrmListController<CrmDeal> {
  @override
  String get doctype => CrmProvider.deal;

  @override
  String get formRoute => AppRoutes.CRM_DEAL_FORM;

  @override
  List<String> get listFields => const [
    'name',
    'organization',
    'organization_name',
    'lead_name',
    'first_name',
    'last_name',
    'status',
    'deal_value',
    'currency',
    'expected_closure_date',
    'deal_owner',
    'modified',
  ];

  @override
  List<String> get searchFields => const [
    'organization',
    'lead_name',
    'first_name',
    'last_name',
    'mobile_no',
    'email',
  ];

  @override
  Map<String, String> get sortOptions => const {
    'Last updated': 'modified desc',
    'Closing date': 'expected_closure_date asc',
    'Highest value': 'deal_value desc',
    'Newest first': 'creation desc',
  };

  /// Whether the list is limited to deals still being worked on.
  bool get isOpenOnly => activeFilters['status'] is List;

  void toggleOpen() {
    if (isOpenOnly) {
      activeFilters.remove('status');
    } else {
      activeFilters['status'] = [
        'in',
        [
          for (final stage in stages)
            if (!stage.isClosed) stage.name,
        ],
      ];
    }
    rows.clear();
    fetch(clear: true);
  }

  @override
  CrmDeal parse(Map<String, dynamic> json) => CrmDeal.fromJson(json);

  @override
  String nameOf(CrmDeal row) => row.name;

  @override
  (String, List<String>) summaryOf(CrmDeal row) =>
      (row.title, [row.leadName, row.phoneNumber, row.status]);
}
