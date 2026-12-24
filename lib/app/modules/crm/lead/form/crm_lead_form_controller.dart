import 'package:flutter/material.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';

class CrmLeadFormController extends CrmRecordFormController<CrmLead> {
  @override
  String get doctype => CrmProvider.lead;

  @override
  String get noun => 'lead';

  @override
  String get ownerField => 'lead_owner';

  @override
  List<CrmField> get fields => const [
    CrmField('first_name', 'First name', Icons.person_outline,
        required: true, capitalization: TextCapitalization.words),
    CrmField('last_name', 'Last name', Icons.person_outline,
        capitalization: TextCapitalization.words),
    CrmField('organization', 'Organisation', Icons.business_outlined,
        capitalization: TextCapitalization.words),
    CrmField('job_title', 'Job title', Icons.badge_outlined,
        capitalization: TextCapitalization.words),
    CrmField('mobile_no', 'Mobile', Icons.smartphone_outlined,
        keyboard: TextInputType.phone),
    CrmField('phone', 'Phone', Icons.phone_outlined,
        keyboard: TextInputType.phone),
    CrmField('email', 'Email', Icons.email_outlined,
        keyboard: TextInputType.emailAddress),
    CrmField('website', 'Website', Icons.language,
        keyboard: TextInputType.url),
    CrmField.link('source', 'Source', Icons.campaign_outlined,
        'CRM Lead Source'),
    CrmField.link('industry', 'Industry', Icons.factory_outlined,
        'CRM Industry'),
    CrmField.link('territory', 'Territory', Icons.map_outlined,
        'CRM Territory'),
  ];

  @override
  CrmLead parse(Map<String, dynamic> json) => CrmLead.fromJson(json);

  @override
  String titleOf(CrmLead record) => record.title;

  @override
  String statusOf(CrmLead record) => record.status;

  @override
  String ownerOf(CrmLead record) => record.leadOwner;

  @override
  String modifiedOf(CrmLead record) => record.modified;

  @override
  Future<String> create(Map<String, dynamic> values) async {
    final response = await crm.create(
      doctype,
      newLeadPayload(owner: me, values: values),
    );
    return crmText(response.data['data']['name']);
  }
}
