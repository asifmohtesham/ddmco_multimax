import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_contact_launcher.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_field.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_open.dart';
import 'package:multimax/app/modules/crm/crm_outcome_draft.dart';
import 'package:multimax/app/modules/crm/crm_record_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_layout.dart';
import 'package:multimax/app/modules/crm/widgets/crm_assignee_row.dart';
import 'package:multimax/app/modules/crm/widgets/crm_outcome_form.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';

/// What the call card opens one level down.
enum CrmLeadSection {
  activity('Activity', Icons.history),
  notes('Notes', Icons.sticky_note_2_outlined),
  tasks('Tasks', Icons.task_alt),
  details('Details', Icons.person_outline);

  const CrmLeadSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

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

  // ── Layout ───────────────────────────────────────────────────────────────

  late final layout = CrmLeadLayout.saved.obs;

  void useLayout(CrmLeadLayout picked) {
    if (picked == layout.value) return;
    section.value = null;
    layout.value = picked;
  }

  /// The part the call card has open, or null for the card itself.
  final section = Rxn<CrmLeadSection>();

  /// What the timeline shows, and whether its details are unfolded.
  final historyFilter = 'All'.obs;
  final showsDetails = false.obs;

  /// The call or chat being recorded on the page itself, not in a sheet.
  final draft = Rxn<CrmOutcomeDraft>();

  bool get isLost => stageOf(record.value?.status ?? '')?.isLost ?? false;

  String personLabel(String user) => user == me ? 'You' : ownerLabel(user);

  /// The name of a follow-up made without typing one.
  String get followUpTitle {
    final lead = record.value;
    if (lead == null) return 'Call';
    return 'Call ${crmFirst([lead.firstName, lead.title])}';
  }

  bool get _isInSection =>
      layout.value == CrmLeadLayout.callCard && section.value != null && !isNew;

  @override
  bool get hasUnsavedText =>
      super.hasUnsavedText || (draft.value?.hasUnsavedText ?? false);

  @override
  bool get canEdit => super.canEdit && draft.value == null;

  @override
  bool get canLeave => super.canLeave && draft.value == null && !_isInSection;

  @override
  void goBack() {
    if (draft.value != null) {
      dropDraft();
    } else if (_isInSection) {
      _leaveSection();
    } else {
      super.goBack();
    }
  }

  void _leaveSection() {
    void close() {
      if (isEditable) revert();
      section.value = null;
    }

    if (isDirty.value) {
      GlobalDialog.showUnsavedChanges(onDiscard: close);
    } else {
      close();
    }
  }

  @override
  void edit() {
    super.edit();
    if (isEditable && layout.value == CrmLeadLayout.callCard) {
      section.value = CrmLeadSection.details;
    }
  }

  /// Back to reading. A new lead has nothing to go back to and closes.
  void cancelEdit() {
    if (isSaving.value) return;
    if (isNew) {
      page?.navigator?.maybePop();
    } else if (isDirty.value) {
      GlobalDialog.showUnsavedChanges(onDiscard: revert);
    } else {
      revert();
    }
  }

  // ── After a call or chat ─────────────────────────────────────────────────

  @override
  void onContactReturn(CrmContactOutcome outcome) {
    final owner = record.value?.leadOwner ?? '';
    final fresh = CrmOutcomeDraft(
      outcome: outcome,
      timeline: timeline,
      me: me,
      followUpTitle: followUpTitle,
      asksAssignee: owner.isNotEmpty && owner != me,
    );
    if (layout.value == CrmLeadLayout.timeline) {
      draft.value = fresh;
      return;
    }
    showCrmOutcomeSheet(
      fresh,
      stepByStep: layout.value == CrmLeadLayout.callCard,
      onSaved: outcomeSaved,
      assignee: assigneeRow(fresh),
    );
  }

  /// Whether a call or chat is still being recorded on the page. What closes
  /// the lead has to wait for it, or the typed note would be lost.
  bool get _asksAboutContact {
    if (draft.value == null) return false;
    AppNotification.warning('Save or skip the call or chat first.');
    return true;
  }

  @override
  Future<void> chooseOwner() async {
    if (_asksAboutContact) return;
    await super.chooseOwner();
  }

  Widget assigneeRow(CrmOutcomeDraft draft) =>
      CrmAssigneeRow(form: this, draft: draft);

  void outcomeSaved(CrmOutcomeDraft saved) {
    if (draft.value == saved) draft.value = null;
    AppNotification.success(
      saved.due.value != null ? 'Saved, and the follow-up is set' : 'Saved',
    );
  }

  Future<void> dropDraft() async {
    final current = draft.value;
    if (current == null || !await mayDropCrmOutcome(current)) return;
    if (draft.value == current) draft.value = null;
  }

  // ── Conversion ───────────────────────────────────────────────────────────

  final isConverting = false.obs;

  @override
  bool get isBusy =>
      super.isBusy || isConverting.value || isOpeningDeal.value;

  /// The server refuses a lost lead, and a converted one already has a deal.
  bool get canConvert {
    final lead = record.value;
    return lead != null &&
        !lead.converted &&
        !(stageOf(lead.status)?.isLost ?? lead.lostReason.isNotEmpty);
  }

  Future<void> confirmConvert() async {
    if (isBusy || _asksAboutContact) return;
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
      if (!isClosed && !await _replaceWithDeal(deal)) await load();
    } catch (error) {
      AppNotification.error(crmErrorText(error));
    } finally {
      isConverting.value = false;
    }
  }

  /// False when another deal stays open because of text that is not saved.
  Future<bool> _replaceWithDeal(String deal) async {
    if (!await closeCrmForm(AppRoutes.CRM_DEAL_FORM)) return false;
    if (isClosed) return true;
    Get.offNamed(
      AppRoutes.CRM_DEAL_FORM,
      arguments: {'name': deal, 'mode': 'view'},
    );
    return true;
  }

  final isOpeningDeal = false.obs;

  bool get hasDeal => record.value?.converted ?? false;

  /// Opens the deal this lead became.
  Future<void> openDeal() async {
    if (isBusy || _asksAboutContact) return;
    if (isDirty.value) {
      AppNotification.warning('Save your changes first.');
      return;
    }
    isOpeningDeal.value = true;
    try {
      final deal = await crm.dealOf(name);
      if (isClosed) return;
      if (deal.isEmpty) {
        AppNotification.error(
          'Its deal could not be found. It may belong to someone else.',
        );
        return;
      }
      await _replaceWithDeal(deal);
    } catch (error) {
      AppNotification.error(crmErrorText(error));
    } finally {
      isOpeningDeal.value = false;
    }
  }
}
