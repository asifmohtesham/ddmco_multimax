import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/crm/crm_edit_controller.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_controller.dart';
import 'package:multimax/app/modules/global_widgets/global_dialog.dart';

C? _find<C extends CrmEditController<dynamic>>() =>
    Get.isRegistered<C>() ? Get.find<C>() : null;

/// The CRM forms on the page stack, by route. There is at most one of each.
Map<String, CrmEditController<dynamic>> _openForms() => {
  AppRoutes.CRM_LEAD_FORM: ?_find<CrmLeadFormController>(),
  AppRoutes.CRM_DEAL_FORM: ?_find<CrmDealFormController>(),
  AppRoutes.CRM_TASK_FORM: ?_find<CrmTaskFormController>(),
};

/// Opens a record from outside the CRM pages, such as a reminder.
///
/// Two forms of one kind would share one controller, and the second would
/// show the first one's record. So a form of that kind already on the stack
/// is closed first, with everything above it; if text would be lost, the user is asked.
Future<void> openCrmRecord(String route, String name) async {
  final forms = _openForms();
  final current = forms[route];
  if (current != null) {
    final writing =
        forms.values.any((form) => form.isDirty.value || form.isBusy) ||
        (Get.isBottomSheetOpen ?? false) ||
        (Get.isDialogOpen ?? false);
    if (writing) {
      final discard = await GlobalDialog.confirm(
        title: 'Discard your changes?',
        message:
            'Opening the reminder closes a form with changes that are not '
            'saved.',
        confirmText: 'Discard and open',
        confirmColor: AppColors.orange700,
        icon: Icons.warning_amber_rounded,
      );
      if (discard != true) return;
    }
    if (current.name == name && !writing) {
      Get.until((page) => page.settings.name == route || page.isFirst);
      await current.reloadDocument();
      return;
    }
    var closed = false;
    Get.until((page) {
      if (closed || page.isFirst) return true;
      closed = page.settings.name == route;
      return false;
    });
    await current.closed;
  }
  await Get.toNamed(route, arguments: {'name': name, 'mode': 'view'});
}
