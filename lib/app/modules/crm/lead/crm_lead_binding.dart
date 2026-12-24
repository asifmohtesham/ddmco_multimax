import 'package:get/get.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/lead/crm_lead_controller.dart';

class CrmLeadBinding extends Bindings {
  @override
  void dependencies() {
    CrmProvider.register();
    Get.lazyPut(() => CrmLeadController());
  }
}
