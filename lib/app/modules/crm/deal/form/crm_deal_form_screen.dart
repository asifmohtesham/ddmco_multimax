import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_deal.dart';
import 'package:multimax/app/modules/crm/crm_record_form_screen.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_controller.dart';
import 'package:multimax/app/modules/global_widgets/doc_section_card.dart';

class CrmDealFormScreen extends GetView<CrmDealFormController> {
  const CrmDealFormScreen({super.key});

  @override
  Widget build(BuildContext context) => CrmRecordFormScreen<CrmDeal>(
    controller: controller,
    extraSections: (context, deal) => [
      if (deal.contacts.isNotEmpty)
        DocSectionCard(
          title: 'Contacts',
          children: [
            for (final contact in deal.contacts) _contact(context, contact),
          ],
        ),
    ],
  );

  Widget _contact(BuildContext context, CrmDealContact contact) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(contact.title, style: theme.textTheme.titleSmall),
          if (contact.mobileNo.isNotEmpty) Text(contact.mobileNo, style: muted),
          if (contact.email.isNotEmpty) Text(contact.email, style: muted),
        ],
      ),
    );
  }
}
