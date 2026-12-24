import 'package:get/get.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

class CrmLeadFormBinding extends Bindings {
  @override
  void dependencies() {
    CrmProvider.register();
    Get.lazyPut(() => CrmLeadFormController());
  }
}
