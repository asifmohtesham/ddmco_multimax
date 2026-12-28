import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_activity.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/models/crm_note.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_parts.dart';
import 'package:multimax/app/modules/crm/widgets/crm_activity_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_follow_up.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_notes_tab.dart';
import 'package:multimax/app/modules/crm/widgets/crm_record_fields.dart';
import 'package:multimax/app/modules/crm/widgets/crm_tasks_tab.dart';
import 'package:multimax/app/modules/global_widgets/form_bottom_dock.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';

/// What each filter shows; null shows everything.
const _filters = <String, Set<String>?>{
  'All': null,
  'Calls': {'call'},
  'Notes': {'note'},
  'Tasks': {},
  'Changes': {'change', 'creation', 'attachment'},
};

/// The page of the "One timeline" layout.
List<Widget> crmLeadTimeline(CrmLeadFormController form, CrmLead lead) {
  final timeline = form.timeline;
  final filter = form.historyFilter.value;
  return [
    CrmLeadInlineOutcome(form: form),
    CrmLeadHead(form: form, lead: lead),
    CrmLeadOutcomeBanner(form: form, lead: lead),
    _DetailsFold(form: form, lead: lead),
    if (timeline.isLoaded.value) ...[
      _FilterChips(form: form),
      if (filter == 'All' || filter == 'Tasks')
        ..._tasks(form, withClosed: filter == 'Tasks'),
      ..._history(form, _filters[filter]),
    ] else
      // Loading, or what failed.
      CrmLeadHistory(form: form, builder: (_) => const SizedBox.shrink()),
  ];
}

List<Widget> _tasks(CrmLeadFormController form, {required bool withClosed}) {
  final tasks = form.timeline.timeline.value.tasks;
  final open = openTasks(tasks);
  Widget tile(CrmTask task) => CrmRecordTaskTile(
    timeline: form.timeline,
    task: task,
    ownerLabel: form.personLabel,
  );
  return [
    CrmLeadNextFollowUp(form: form),
    for (final task in open.skip(1)) tile(task),
    if (open.isNotEmpty)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => showCrmFollowUpSheet(
            form.timeline,
            title: form.followUpTitle,
            me: form.me,
          ),
          icon: const Icon(Icons.add),
          label: const Text('Another follow-up'),
        ),
      ),
    if (withClosed && tasks.any((task) => task.isClosed)) ...[
      const _Heading('Finished'),
      for (final task in tasks.where((task) => task.isClosed)) tile(task),
    ],
  ];
}

/// Notes stand in the history with their text. The line that only says a note
/// was added is left out while that note is there.
List<Widget> _history(CrmLeadFormController form, Set<String>? kinds) {
  if (kinds != null && kinds.isEmpty) return const [CrmEndOfList()];
  final data = form.timeline.timeline.value;
  bool isWanted(String kind) => kinds == null || kinds.contains(kind);
  final undated = DateTime(0);
  final entries = <({DateTime at, CrmActivity? activity, CrmNote? note})>[
    for (final activity in data.activities)
      if (isWanted(activity.kind) &&
          !(activity.kind == 'note' &&
              data.notes.any((n) => activity.text.endsWith(': ${n.title}'))))
        (at: activity.at ?? undated, activity: activity, note: null),
    if (isWanted('note'))
      for (final note in data.notes)
        (at: crmDate(note.modified) ?? undated, activity: null, note: note),
  ]..sort((a, b) => b.at.compareTo(a.at));
  if (entries.isEmpty) {
    return const [
      FormEmptyState(
        icon: Icons.history,
        message: 'Nothing has happened here yet.',
      ),
    ];
  }
  final now = DateTime.now();
  final rows = <Widget>[];
  String? day;
  for (final entry in entries) {
    final its = entry.at == undated ? 'No date' : crmDayLabel(entry.at, now);
    if (its != day) rows.add(_Heading(day = its));
    final note = entry.note;
    rows.add(
      note != null
          ? CrmNoteCard(
              timeline: form.timeline,
              note: note,
              ownerLabel: form.personLabel,
            )
          : CrmActivityRow(
              activity: entry.activity!,
              ownerLabel: form.personLabel,
              timeOnly: true,
            ),
    );
  }
  return [...rows, const CrmEndOfList()];
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.labelLarge?.copyWith(color: context.scheme.textMuted),
    ),
  );
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.form});

  final CrmLeadFormController form;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in _filters.keys)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Obx(
                () => ChoiceChip(
                  label: Text(filter),
                  selected: form.historyFilter.value == filter,
                  onSelected: (_) => form.historyFilter.value = filter,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The fields, folded into one line until they are wanted.
class _DetailsFold extends StatelessWidget {
  const _DetailsFold({required this.form, required this.lead});

  final CrmLeadFormController form;
  final CrmLead lead;

  @override
  Widget build(BuildContext context) => Obx(() {
    final isOpen = form.showsDetails.value;
    final summary = [
      lead.organization,
      lead.jobTitle,
      lead.source,
    ].where((text) => text.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: form.showsDetails.toggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    summary.isEmpty ? 'Details' : summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.scheme.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isOpen ? 'Hide details' : 'Show details',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Icon(isOpen ? Icons.expand_less : Icons.expand_more),
              ],
            ),
          ),
        ),
        if (isOpen) CrmRecordFields(controller: form),
      ],
    );
  });
}

/// Note, WhatsApp and Call.
class CrmLeadTimelineDock extends StatelessWidget {
  const CrmLeadTimelineDock({
    super.key,
    required this.form,
    required this.lead,
  });

  final CrmLeadFormController form;
  final CrmLead lead;

  @override
  Widget build(BuildContext context) => FormBottomDock(
    child: Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => showCrmNoteSheet(form.timeline),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              alignment: AlignmentDirectional.centerStart,
            ),
            child: const Text(
              'Write a note',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        IconButton(
          tooltip: 'WhatsApp',
          onPressed: crmLeadWhatsapp(form, lead),
          icon: const Icon(Icons.chat_outlined),
        ),
        Expanded(child: CrmLeadCallButton(form: form, lead: lead)),
      ],
    ),
  );
}
