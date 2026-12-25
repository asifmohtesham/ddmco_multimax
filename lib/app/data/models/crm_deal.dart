import 'package:multimax/app/data/models/crm_json.dart';

class CrmDealContact {
  const CrmDealContact({
    required this.contact,
    this.fullName = '',
    this.email = '',
    this.mobileNo = '',
    this.isPrimary = false,
  });

  factory CrmDealContact.fromJson(Map<String, dynamic> json) => CrmDealContact(
    contact: crmText(json['contact']),
    fullName: crmText(json['full_name']),
    email: crmText(json['email']),
    mobileNo: crmFirst([crmText(json['mobile_no']), crmText(json['phone'])]),
    isPrimary: crmBool(json['is_primary']),
  );

  final String contact;
  final String fullName;
  final String email;
  final String mobileNo;
  final bool isPrimary;

  String get title => crmFirst([fullName, contact]);
}

/// A Frappe CRM `CRM Deal`. Not ERPNext's `Opportunity`.
class CrmDeal {
  const CrmDeal({
    required this.name,
    this.organization = '',
    this.organizationName = '',
    this.lead = '',
    this.leadName = '',
    this.status = '',
    this.dealOwner = '',
    this.dealValue = 0,
    this.expectedDealValue = 0,
    this.expectedClosureDate = '',
    this.currency = '',
    this.probability = 0,
    this.nextStep = '',
    this.source = '',
    this.territory = '',
    this.email = '',
    this.mobileNo = '',
    this.lostReason = '',
    this.lostNotes = '',
    this.contacts = const [],
    this.modified = '',
  });

  factory CrmDeal.fromJson(Map<String, dynamic> json) {
    final contacts = crmRows(
      json['contacts'],
    ).map(CrmDealContact.fromJson).toList();
    return CrmDeal(
      name: crmText(json['name']),
      organization: crmText(json['organization']),
      organizationName: crmText(json['organization_name']),
      lead: crmText(json['lead']),
      // Empty on a deal that came from no lead; its contact is then here.
      leadName: crmFirst([
        crmText(json['lead_name']),
        '${crmText(json['first_name'])} ${crmText(json['last_name'])}'.trim(),
      ]),
      status: crmText(json['status']),
      dealOwner: crmText(json['deal_owner']),
      dealValue: crmDouble(json['deal_value']),
      expectedDealValue: crmDouble(json['expected_deal_value']),
      expectedClosureDate: crmText(json['expected_closure_date']),
      currency: crmText(json['currency']),
      probability: crmDouble(json['probability']),
      nextStep: crmText(json['next_step']),
      source: crmText(json['source']),
      territory: crmText(json['territory']),
      email: crmText(json['email']),
      mobileNo: crmFirst([crmText(json['mobile_no']), crmText(json['phone'])]),
      lostReason: crmText(json['lost_reason']),
      lostNotes: crmText(json['lost_notes']),
      contacts: [
        ...contacts.where((c) => c.isPrimary),
        ...contacts.where((c) => !c.isPrimary),
      ],
      modified: crmText(json['modified']),
    );
  }

  final String name;
  final String organization;
  final String organizationName;
  final String lead;
  final String leadName;
  final String status;
  final String dealOwner;
  final double dealValue;
  final double expectedDealValue;

  /// `yyyy-MM-dd`, or blank.
  final String expectedClosureDate;
  final String currency;
  final double probability;
  final String nextStep;
  final String source;
  final String territory;
  final String email;
  final String mobileNo;
  final String lostReason;
  final String lostNotes;

  /// The primary contact first.
  final List<CrmDealContact> contacts;
  final String modified;

  String get title =>
      crmFirst([organization, organizationName, leadName, name]);
  String get phoneNumber =>
      crmFirst([mobileNo, for (final contact in contacts) contact.mobileNo]);
}
