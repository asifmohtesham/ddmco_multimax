import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/crm_record_form_screen.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

class CrmLeadFormScreen extends GetView<CrmLeadFormController> {
  const CrmLeadFormScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      CrmRecordFormScreen(controller: controller);
}
