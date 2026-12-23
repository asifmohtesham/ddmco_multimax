import 'package:get/get.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/data/providers/delivery_note_provider.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/data/providers/work_order_provider.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_controller.dart';

class DeliveryNoteFormBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<DeliveryNoteFormController>(
      () => DeliveryNoteFormController(),
    );
    Get.lazyPut<StorageService>(()=>StorageService());
    Get.lazyPut<WorkOrderProvider>(() => WorkOrderProvider());
    Get.lazyPut<DeliveryNoteProvider>(() => DeliveryNoteProvider(), fenix: true);
    Get.lazyPut<PosUploadProvider>(() => PosUploadProvider(), fenix: true);
    Get.lazyPut<PackingSlipProvider>(() => PackingSlipProvider(), fenix: true);
  }
}
