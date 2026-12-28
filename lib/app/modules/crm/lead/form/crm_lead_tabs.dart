import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_parts.dart';
import 'package:multimax/app/modules/crm/widgets/crm_follow_up.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_record_fields.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/form_bottom_dock.dart';

/// The Details tab of the "Tabs and dock" layout.
List<Widget> crmLeadTabsDetails(CrmLeadFormController form, CrmLead lead) => [
  CrmLeadHead(form: form, lead: lead),
  CrmLeadOutcomeBanner(form: form, lead: lead),
  CrmLeadHistory(
    form: form,
    builder: (_) => CrmLeadNextFollowUp(form: form),
  ),
  CrmRecordFields(controller: form),
  if (form.canConvert)
    DocTypeGuard(
      doctype: CrmProvider.deal,
      permType: 'create',
      child: AsyncFilledButton(
        busy: form.isConverting,
        onPressed: form.confirmConvert,
        icon: const Icon(Icons.handshake_outlined),
        label: 'Convert to deal',
        loadingLabel: 'Converting',
      ),
    ),
];

/// WhatsApp, Note, Follow-up and Call.
class CrmLeadTabsDock extends StatelessWidget {
  const CrmLeadTabsDock({super.key, required this.form, required this.lead});

  final CrmLeadFormController form;
  final CrmLead lead;

  @override
  Widget build(BuildContext context) => FormBottomDock(
    child: Row(
      children: [
        _action(
          context,
          Icons.chat_outlined,
          'WhatsApp',
          crmLeadWhatsapp(form, lead),
        ),
        _action(
          context,
          Icons.sticky_note_2_outlined,
          'Note',
          () => showCrmNoteSheet(form.timeline),
        ),
        _action(
          context,
          Icons.event_outlined,
          'Follow-up',
          () => showCrmFollowUpSheet(
            form.timeline,
            title: form.followUpTitle,
            me: form.me,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          flex: 4,
          child: CrmLeadCallButton(form: form, lead: lead, height: 56),
        ),
      ],
    ),
  );

  Widget _action(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback? onTap,
  ) {
    final ink = onTap == null
        ? Theme.of(context).disabledColor
        : context.scheme.text;
    return Expanded(
      flex: 3,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 22, color: ink),
                const SizedBox(height: 2),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: Theme.of(
                        context,
                      ).textTheme.labelMedium?.copyWith(color: ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
