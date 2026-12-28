import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_parts.dart';
import 'package:multimax/app/modules/crm/widgets/crm_activity_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_notes_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_record_fields.dart';
import 'package:multimax/app/modules/crm/widgets/crm_tasks_tab.dart';
import 'package:multimax/app/modules/global_widgets/form_bottom_dock.dart';

/// The card of the "Call card" layout: what to know before the next call.
List<Widget> crmLeadCallCard(CrmLeadFormController form, CrmLead lead) => [
  CrmLeadInlineOutcome(form: form),
  CrmLeadHead(form: form, lead: lead),
  CrmLeadOutcomeBanner(form: form, lead: lead),
  CrmLeadHistory(form: form, builder: (context) => _briefing(form)),
  _Sections(form: form),
];

Widget _briefing(CrmLeadFormController form) {
  final data = form.timeline.timeline.value;
  CrmNote? last;
  for (final note in data.notes) {
    if (last == null || note.modified.compareTo(last.modified) > 0) last = note;
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CrmLeadNextFollowUp(form: form),
      if (last != null)
        CrmNoteCard(
          timeline: form.timeline,
          note: last,
          ownerLabel: form.personLabel,
          caption: 'Last note',
        )
      else
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              data.activities.any((activity) => activity.kind == 'call')
                  ? 'No notes yet.'
                  : 'No calls or notes yet.',
            ),
          ),
        ),
    ],
  );
}

/// Opens Activity, Notes, Tasks and Details.
class _Sections extends StatelessWidget {
  const _Sections({required this.form});

  final CrmLeadFormController form;

  @override
  Widget build(BuildContext context) => Obx(() {
    final data = form.timeline.timeline.value;
    final loaded = form.timeline.isLoaded.value;
    final counts = {
      CrmLeadSection.activity: data.activities.length,
      CrmLeadSection.notes: data.notes.length,
      CrmLeadSection.tasks: data.tasks.where((task) => !task.isClosed).length,
    };
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final section in CrmLeadSection.values)
            ListTile(
              leading: Icon(section.icon, color: context.scheme.textMuted),
              title: Text(section.label),
              onTap: () => form.section.value = section,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loaded && counts[section] != null)
                    Text(
                      '${counts[section]}',
                      style: TextStyle(color: context.scheme.textMuted),
                    ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, color: context.scheme.textSubtle),
                ],
              ),
            ),
        ],
      ),
    );
  });
}

/// The part that is open one level below the card, or null.
Widget? crmLeadSectionPage(CrmLeadFormController form) =>
    switch (form.section.value) {
      null => null,
      CrmLeadSection.activity => CrmActivityTab(
        key: const ValueKey(CrmLeadSection.activity),
        timeline: form.timeline,
        ownerLabel: form.personLabel,
      ),
      CrmLeadSection.notes => CrmNotesTab(
        key: const ValueKey(CrmLeadSection.notes),
        timeline: form.timeline,
        ownerLabel: form.personLabel,
      ),
      CrmLeadSection.tasks => CrmTasksTab(
        key: const ValueKey(CrmLeadSection.tasks),
        timeline: form.timeline,
        ownerLabel: form.personLabel,
      ),
      CrmLeadSection.details => CrmFormTab(
        key: const ValueKey(CrmLeadSection.details),
        children: [CrmRecordFields(controller: form)],
      ),
    };

/// One big Call button, with WhatsApp and Note beside it.
class CrmLeadCallDock extends StatelessWidget {
  const CrmLeadCallDock({super.key, required this.form, required this.lead});

  final CrmLeadFormController form;
  final CrmLead lead;

  static const _height = 60.0;

  @override
  Widget build(BuildContext context) => FormBottomDock(
    child: Row(
      children: [
        Expanded(
          child: CrmLeadCallButton(
            form: form,
            lead: lead,
            label: 'Call ${crmFirst([lead.firstName, lead.title])}',
            height: _height,
          ),
        ),
        for (final (icon, tooltip, action) in [
          (Icons.chat_outlined, 'WhatsApp', crmLeadWhatsapp(form, lead)),
          (
            Icons.edit_note,
            'Write a note',
            () => showCrmNoteSheet(form.timeline),
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: IconButton.outlined(
              tooltip: tooltip,
              onPressed: action,
              icon: Icon(icon),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(_height),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
