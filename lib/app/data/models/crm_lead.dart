import 'package:multimax/app/data/models/crm_json.dart';

/// A Frappe CRM `CRM Lead`. Not ERPNext's `Lead`.
class CrmLead {
  const CrmLead({
    required this.name,
    this.firstName = '',
    this.lastName = '',
    this.leadName = '',
    this.organization = '',
    this.jobTitle = '',
    this.status = '',
    this.email = '',
    this.mobileNo = '',
    this.phone = '',
    this.website = '',
    this.source = '',
    this.industry = '',
    this.territory = '',
    this.leadOwner = '',
    this.converted = false,
    this.lostReason = '',
    this.lostNotes = '',
    this.modified = '',
  });

  factory CrmLead.fromJson(Map<String, dynamic> json) => CrmLead(
    name: crmText(json['name']),
    firstName: crmText(json['first_name']),
    lastName: crmText(json['last_name']),
    leadName: crmText(json['lead_name']),
    organization: crmText(json['organization']),
    jobTitle: crmText(json['job_title']),
    status: crmText(json['status']),
    email: crmText(json['email']),
    mobileNo: crmText(json['mobile_no']),
    phone: crmText(json['phone']),
    website: crmText(json['website']),
    source: crmText(json['source']),
    industry: crmText(json['industry']),
    territory: crmText(json['territory']),
    leadOwner: crmText(json['lead_owner']),
    converted: crmBool(json['converted']),
    lostReason: crmText(json['lost_reason']),
    lostNotes: crmText(json['lost_notes']),
    modified: crmText(json['modified']),
  );

  final String name;
  final String firstName;
  final String lastName;
  final String leadName;
  final String organization;
  final String jobTitle;
  final String status;
  final String email;
  final String mobileNo;
  final String phone;
  final String website;
  final String source;
  final String industry;
  final String territory;
  final String leadOwner;
  final bool converted;
  final String lostReason;
  final String lostNotes;
  final String modified;

  String get title => crmFirst([leadName, firstName, organization, name]);
  String get phoneNumber => crmFirst([mobileNo, phone]);
}
