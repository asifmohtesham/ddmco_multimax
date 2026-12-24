import 'package:get/get.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/task/crm_task_controller.dart';

class CrmTaskBinding extends Bindings {
  @override
  void dependencies() {
    CrmProvider.register();
    Get.lazyPut(() => CrmTaskController());
  }
}
