import 'package:get/get.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_controller.dart';

class CrmDealFormBinding extends Bindings {
  @override
  void dependencies() {
    CrmProvider.register();
    Get.lazyPut(() => CrmDealFormController());
  }
}
