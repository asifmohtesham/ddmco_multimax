import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/crm_record_form_screen.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';

class CrmLeadFormScreen extends GetView<CrmLeadFormController> {
  const CrmLeadFormScreen({super.key});

  @override
  Widget build(BuildContext context) => CrmRecordFormScreen<CrmLead>(
    controller: controller,
    extraActions: (_) => [
      if (controller.canConvert)
        DocTypeGuard(
          doctype: CrmProvider.deal,
          permType: 'create',
          child: AsyncFilledButton(
            busy: controller.isConverting,
            onPressed: controller.confirmConvert,
            icon: const Icon(Icons.handshake_outlined),
            label: 'Convert to deal',
            loadingLabel: 'Converting',
          ),
        ),
      if (controller.hasDeal)
        DocTypeGuard(
          doctype: CrmProvider.deal,
          child: AsyncFilledButton(
            busy: controller.isOpeningDeal,
            onPressed: controller.openDeal,
            icon: const Icon(Icons.handshake_outlined),
            label: 'Open deal',
            loadingLabel: 'Opening',
          ),
        ),
    ],
  );
}
