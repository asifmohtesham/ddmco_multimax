import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/crm/crm_list_screen.dart';
import 'package:multimax/app/modules/crm/lead/crm_lead_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/generic_document_card.dart';

class CrmLeadScreen extends GetView<CrmLeadController> {
  const CrmLeadScreen({super.key});

  @override
  Widget build(BuildContext context) => CrmListScreen<CrmLead>(
    controller: controller,
    title: 'Lead',
    noun: 'lead',
    icon: Icons.person_add_alt_1_outlined,
    cardBuilder: _card,
  );

  Widget _card(BuildContext context, CrmLead lead) => GenericDocumentCard(
    title: lead.title,
    subtitle: lead.organization == lead.title ? '' : lead.organization,
    trailing: CrmStagePill(
      label: lead.status,
      color: controller.stageOf(lead.status)?.color ?? '',
    ),
    isExpanded: false,
    navigatesOnTap: true,
    onTap: () => controller.open(lead),
    stats: [
      if (lead.phoneNumber.isNotEmpty)
        GenericDocumentCard.buildIconStat(
          context,
          Icons.phone_outlined,
          lead.phoneNumber,
        ),
      if (lead.leadOwner.isNotEmpty)
        GenericDocumentCard.buildIconStat(
          context,
          Icons.person_outline,
          controller.ownerLabel(lead.leadOwner),
        ),
      GenericDocumentCard.buildIconStat(
        context,
        Icons.history,
        FormattingHelper.getRelativeTime(lead.modified),
      ),
    ],
  );
}
