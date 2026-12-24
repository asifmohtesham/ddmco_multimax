import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_deal.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_list_screen.dart';
import 'package:multimax/app/modules/crm/deal/crm_deal_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/generic_document_card.dart';
import 'package:multimax/app/modules/global_widgets/header_choice_row.dart';

class CrmDealScreen extends GetView<CrmDealController> {
  const CrmDealScreen({super.key});

  @override
  Widget build(BuildContext context) => CrmListScreen<CrmDeal>(
    controller: controller,
    title: 'Deal',
    noun: 'deal',
    icon: Icons.handshake_outlined,
    cardBuilder: _card,
    extraChoices: () => [
      if (controller.stages.isNotEmpty)
        HeaderChoiceOption(
          id: 'open',
          groupId: 'stage',
          label: 'Open',
          semanticLabel: 'Open deals, not won or lost',
          selected: controller.isOpenOnly,
          selectedHint: 'Activate to show every deal',
          onPressed: controller.toggleOpen,
        ),
    ],
  );

  Widget _card(BuildContext context, CrmDeal deal) => GenericDocumentCard(
    title: deal.title,
    subtitle: deal.leadName == deal.title ? '' : deal.leadName,
    trailing: CrmStagePill(
      label: deal.status,
      color: controller.stageOf(deal.status)?.color ?? '',
    ),
    isExpanded: false,
    navigatesOnTap: true,
    onTap: () => controller.open(deal),
    stats: [
      if (deal.dealValue > 0)
        GenericDocumentCard.buildIconStat(
          context,
          Icons.payments_outlined,
          crmAmount(deal.dealValue, deal.currency),
        ),
      if (deal.expectedClosureDate.isNotEmpty)
        GenericDocumentCard.buildIconStat(
          context,
          Icons.event_outlined,
          crmDateLabel(deal.expectedClosureDate),
        ),
      if (deal.dealOwner.isNotEmpty)
        GenericDocumentCard.buildIconStat(
          context,
          Icons.person_outline,
          controller.ownerLabel(deal.dealOwner),
        ),
    ],
  );
}
