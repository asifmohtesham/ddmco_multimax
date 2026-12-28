import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_call_card.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_history_list.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_layout.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_parts.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_tabs.dart';
import 'package:multimax/app/modules/crm/widgets/crm_activity_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_edit_scaffold.dart';
import 'package:multimax/app/modules/crm/widgets/crm_notes_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_record_fields.dart';
import 'package:multimax/app/modules/crm/widgets/crm_tasks_tab.dart';

/// A lead, in the layout its user picked ([CrmLeadLayout]).
class CrmLeadFormScreen extends GetView<CrmLeadFormController> {
  const CrmLeadFormScreen({super.key});

  @override
  Widget build(BuildContext context) => CrmEditScaffold<CrmLead>(
    controller: controller,
    details: _details,
    // A question about a call stands at the top; go there when it comes up.
    detailsKey: () => ObjectKey(controller.draft.value),
    tabs: (_) => controller.layout.value == CrmLeadLayout.tabs ? _tabs() : null,
    page: (_) => controller.layout.value == CrmLeadLayout.callCard
        ? crmLeadSectionPage(controller)
        : null,
    pageTitle: () => controller.section.value?.label,
    dock: _dock,
    menu: (_) => CrmLeadMenu(form: controller),
  );

  List<Widget> _details(BuildContext context, CrmLead? lead) {
    if (lead == null || controller.isEditable) {
      return [CrmRecordFields(controller: controller)];
    }
    return switch (controller.layout.value) {
      CrmLeadLayout.callCard => crmLeadCallCard(controller, lead),
      CrmLeadLayout.tabs => [
        CrmLeadInlineOutcome(form: controller),
        ...crmLeadTabsDetails(controller, lead),
      ],
      CrmLeadLayout.timeline => crmLeadTimeline(controller, lead),
    };
  }

  List<(String, Widget)> _tabs() => [
    (
      'Activity',
      CrmActivityTab(
        timeline: controller.timeline,
        ownerLabel: controller.personLabel,
      ),
    ),
    (
      'Notes',
      CrmNotesTab(
        timeline: controller.timeline,
        ownerLabel: controller.personLabel,
      ),
    ),
    (
      'Tasks',
      CrmTasksTab(
        timeline: controller.timeline,
        ownerLabel: controller.personLabel,
      ),
    ),
  ];

  Widget? _dock(CrmLead? lead) {
    if (lead == null || controller.isEditable) {
      return CrmLeadSaveDock(form: controller);
    }
    // The question on the page has its own buttons.
    if (controller.draft.value != null) return null;
    return switch (controller.layout.value) {
      CrmLeadLayout.callCard =>
        controller.section.value == null
            ? CrmLeadCallDock(form: controller, lead: lead)
            : null,
      CrmLeadLayout.tabs => CrmLeadTabsDock(form: controller, lead: lead),
      CrmLeadLayout.timeline => CrmLeadTimelineDock(
        form: controller,
        lead: lead,
      ),
    };
  }
}
