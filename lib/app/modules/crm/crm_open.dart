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

/// Makes room for a form of the kind [route] shows. Call it before opening
/// one: two forms of one kind would share one controller, and the second
/// would show the first one's record.
///
/// Only the old form closes; other pages stay. False when the user keeps it
/// because of text that is not saved.
Future<bool> closeCrmForm(String route) async {
  final old = _openForms()[route];
  if (old == null) return true;
  final covered =
      (Get.isBottomSheetOpen ?? false) || (Get.isDialogOpen ?? false);
  if (old.hasUnsavedText || old.isBusy || covered) {
    final discard = await GlobalDialog.confirm(
      title: 'Discard your changes?',
      message: 'The ${old.noun} that is open has changes that are not saved.',
      confirmText: 'Discard and open',
      confirmColor: AppColors.orange700,
      icon: Icons.warning_amber_rounded,
    );
    if (discard != true) return false;
  }
  old.leave();
  await old.closed;
  return true;
}

/// Opens a record from outside the CRM pages, such as a reminder.
Future<void> openCrmRecord(String route, String name) async {
  final current = _openForms()[route];
  if (current != null && current.name == name && Get.currentRoute == route) {
    await current.reloadDocument();
    return;
  }
  if (!await closeCrmForm(route)) return;
  await Get.toNamed(route, arguments: {'name': name, 'mode': 'view'});
}
