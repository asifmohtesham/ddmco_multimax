import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_open.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';

class CrmLeadFormController extends CrmRecordFormController<CrmLead> {
  @override
  String get doctype => CrmProvider.lead;

  @override
  String get noun => 'lead';

  @override
  String get ownerField => 'lead_owner';

  @override
  List<CrmField> get fields => const [
    CrmField(
      'first_name',
      'First name',
      Icons.person_outline,
      required: true,
      capitalization: TextCapitalization.words,
    ),
    CrmField(
      'last_name',
      'Last name',
      Icons.person_outline,
      capitalization: TextCapitalization.words,
    ),
    CrmField(
      'organization',
      'Organisation',
      Icons.business_outlined,
      capitalization: TextCapitalization.words,
    ),
    CrmField(
      'job_title',
      'Job title',
      Icons.badge_outlined,
      capitalization: TextCapitalization.words,
    ),
    CrmField(
      'mobile_no',
      'Mobile',
      Icons.smartphone_outlined,
      keyboard: TextInputType.phone,
    ),
    CrmField(
      'phone',
      'Phone',
      Icons.phone_outlined,
      keyboard: TextInputType.phone,
    ),
    CrmField(
      'email',
      'Email',
      Icons.email_outlined,
      keyboard: TextInputType.emailAddress,
    ),
    CrmField('website', 'Website', Icons.language, keyboard: TextInputType.url),
    CrmField.link(
      'source',
      'Source',
      Icons.campaign_outlined,
      'CRM Lead Source',
    ),
    CrmField.link(
      'industry',
      'Industry',
      Icons.factory_outlined,
      'CRM Industry',
    ),
    CrmField.link(
      'territory',
      'Territory',
      Icons.map_outlined,
      'CRM Territory',
    ),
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
  String phoneOf(CrmLead record) => record.phoneNumber;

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

  // ── Conversion ───────────────────────────────────────────────────────────

  final isConverting = false.obs;

  @override
  bool get isBusy => super.isBusy || isConverting.value;

  /// The server refuses a lost lead, and a converted one already has a deal.
  bool get canConvert {
    final lead = record.value;
    return lead != null &&
        !lead.converted &&
        !(stageOf(lead.status)?.isLost ?? lead.lostReason.isNotEmpty);
  }

  Future<void> confirmConvert() async {
    if (isBusy) return;
    if (isDirty.value) {
      AppNotification.warning('Save your changes before converting.');
      return;
    }
    final confirmed = await GlobalDialog.confirm(
      title: 'Convert to a deal?',
      message:
          'If this email or number already belongs to a contact, '
          'that contact is used.',
      confirmText: 'Convert',
      icon: Icons.handshake_outlined,
    );
    if (confirmed == true && !isClosed) await convert();
  }

  /// Safe to repeat: the server answers with the deal it already made.
  Future<void> convert() async {
    if (isBusy || !canConvert) return;
    isConverting.value = true;
    try {
      final deal = await crm.convertToDeal(name);
      if (isClosed) return;
      if (!await closeCrmForm(AppRoutes.CRM_DEAL_FORM)) {
        await load();
        return;
      }
      if (isClosed) return;
      Get.offNamed(
        AppRoutes.CRM_DEAL_FORM,
        arguments: {'name': deal, 'mode': 'view'},
      );
    } catch (error) {
      AppNotification.error(crmErrorText(error));
    } finally {
      isConverting.value = false;
    }
  }
}
