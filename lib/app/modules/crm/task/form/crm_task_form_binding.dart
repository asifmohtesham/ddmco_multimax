import 'package:get/get.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_controller.dart';

class CrmTaskFormBinding extends Bindings {
  @override
  void dependencies() {
    CrmProvider.register();
    Get.lazyPut(() => CrmTaskFormController());
  }
}
