import 'package:flutter/material.dart';
import 'package:multimax/app/data/models/crm_deal.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';

class CrmDealFormController extends CrmRecordFormController<CrmDeal> {
  static const _dealValue = CrmField(
    'deal_value',
    'Deal value',
    Icons.payments_outlined,
    kind: CrmFieldKind.number,
  );
  static const _expectedValue = CrmField(
    'expected_deal_value',
    'Expected deal value',
    Icons.trending_up,
    kind: CrmFieldKind.number,
  );
  static const _closingDate = CrmField(
    'expected_closure_date',
    'Expected closing date',
    Icons.event_outlined,
    kind: CrmFieldKind.date,
  );

  /// The server makes or finds the organisation and contact from these. The
  /// expected value and date are here because a site can make them mandatory.
  static const _newFields = [
    CrmField(
      'organization_name',
      'Organisation',
      Icons.business_outlined,
      capitalization: TextCapitalization.words,
    ),
    CrmField(
      'first_name',
      'Contact name',
      Icons.person_outline,
      capitalization: TextCapitalization.words,
    ),
    CrmField(
      'mobile_no',
      'Mobile',
      Icons.smartphone_outlined,
      keyboard: TextInputType.phone,
    ),
    CrmField(
      'email',
      'Email',
      Icons.email_outlined,
      keyboard: TextInputType.emailAddress,
    ),
    CrmField('status', 'Stage', Icons.flag_outlined, kind: CrmFieldKind.stage),
    _expectedValue,
    _closingDate,
  ];

  static const _editFields = [
    CrmField(
      'next_step',
      'Next step',
      Icons.arrow_forward,
      capitalization: TextCapitalization.sentences,
    ),
    _dealValue,
    _expectedValue,
    _closingDate,
    CrmField(
      'probability',
      'Probability (%)',
      Icons.percent,
      kind: CrmFieldKind.number,
    ),
    CrmField.link(
      'source',
      'Source',
      Icons.campaign_outlined,
      'CRM Lead Source',
    ),
    CrmField.link(
      'territory',
      'Territory',
      Icons.map_outlined,
      'CRM Territory',
    ),
  ];

  @override
  String get doctype => CrmProvider.deal;

  @override
  String get noun => 'deal';

  @override
  String get ownerField => 'deal_owner';

  @override
  List<CrmField> get fields => isNew ? _newFields : _editFields;

  @override
  CrmDeal parse(Map<String, dynamic> json) => CrmDeal.fromJson(json);

  @override
  String titleOf(CrmDeal record) => record.title;

  @override
  String statusOf(CrmDeal record) => record.status;

  @override
  String ownerOf(CrmDeal record) => record.dealOwner;

  @override
  String phoneOf(CrmDeal record) => record.phoneNumber;

  @override
  String modifiedOf(CrmDeal record) => record.modified;

  @override
  String? problem() =>
      isNew &&
          value('organization_name').trim().isEmpty &&
          value('first_name').trim().isEmpty
      ? 'Enter an organisation or a contact name'
      : null;

  @override
  Future<String> create(Map<String, dynamic> values) =>
      crm.createDeal({'deal_owner': me, ...values});
}
