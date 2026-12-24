import 'package:multimax/app/modules/bom/bom_binding.dart';
import 'package:multimax/app/modules/bom/bom_screen.dart';
import 'package:multimax/app/modules/bom/form/bom_form_binding.dart';
import 'package:multimax/app/modules/bom/form/bom_form_screen.dart';
import 'package:multimax/app/modules/crm/lead/crm_lead_binding.dart';
import 'package:multimax/app/modules/crm/lead/crm_lead_screen.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_binding.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_screen.dart';
import 'package:multimax/app/modules/crm/deal/crm_deal_binding.dart';
import 'package:multimax/app/modules/crm/deal/crm_deal_screen.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_binding.dart';
import 'package:multimax/app/modules/crm/deal/form/crm_deal_form_screen.dart';
import 'package:multimax/app/modules/crm/task/crm_task_binding.dart';
import 'package:multimax/app/modules/crm/task/crm_task_screen.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_binding.dart';
import 'package:multimax/app/modules/crm/task/form/crm_task_form_screen.dart';
import 'package:multimax/app/modules/landed_cost_voucher/form/landed_cost_voucher_form_binding.dart';
import 'package:multimax/app/modules/landed_cost_voucher/form/landed_cost_voucher_form_screen.dart';
import 'package:multimax/app/modules/landed_cost_voucher/landed_cost_voucher_binding.dart';
import 'package:multimax/app/modules/landed_cost_voucher/landed_cost_voucher_screen.dart';
import 'package:multimax/app/modules/job_card/job_card_binding.dart';
import 'package:multimax/app/modules/job_card/job_card_form_screen.dart';
import 'package:multimax/app/modules/job_card/job_card_screen.dart';
import 'package:multimax/app/modules/manufacturing/reports/bom_search/bom_search_binding.dart';
import 'package:multimax/app/modules/manufacturing/reports/bom_search/bom_search_screen.dart';
import 'package:multimax/app/modules/manufacturing/reports/job_card_summary/job_card_summary_binding.dart';
import 'package:multimax/app/modules/manufacturing/reports/job_card_summary/job_card_summary_screen.dart';
import 'package:multimax/app/modules/manufacturing/reports/bom_stock_customer_code/bom_stock_customer_code_binding.dart';
import 'package:multimax/app/modules/manufacturing/reports/bom_stock_customer_code/bom_stock_customer_code_screen.dart';
import 'package:multimax/app/modules/hr/attendance/attendance_binding.dart';
import 'package:multimax/app/modules/hr/attendance/attendance_screen.dart';
import 'package:multimax/app/modules/hr/attendance/month/attendance_month_binding.dart';
import 'package:multimax/app/modules/hr/attendance/month/attendance_month_screen.dart';
import 'package:multimax/app/modules/hr/reports/monthly_attendance_sheet/monthly_attendance_sheet_binding.dart';
import 'package:multimax/app/modules/hr/reports/monthly_attendance_sheet/monthly_attendance_sheet_screen.dart';
import 'package:multimax/app/modules/hr/reports/shift_attendance/shift_attendance_binding.dart';
import 'package:multimax/app/modules/hr/reports/shift_attendance/shift_attendance_screen.dart';
import 'package:multimax/app/modules/hr/reports/employee_hours_utilization/employee_hours_utilization_binding.dart';
import 'package:multimax/app/modules/hr/reports/employee_hours_utilization/employee_hours_utilization_screen.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_binding.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_screen.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_binding.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_screen.dart';
import 'package:multimax/app/modules/material_request/form/material_request_form_binding.dart';
import 'package:multimax/app/modules/material_request/form/material_request_form_screen.dart';
import 'package:multimax/app/modules/work_order/work_order_binding.dart';
import 'package:multimax/app/modules/work_order/work_order_screen.dart';
import 'package:multimax/app/modules/work_order/form/work_order_form_binding.dart';
import 'package:multimax/app/modules/work_order/form/work_order_form_screen.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/auth/login_controller.dart';
import 'package:multimax/app/modules/auth/login_screen.dart';
import 'package:multimax/app/modules/auth/splash/splash_controller.dart';
import 'package:multimax/app/modules/auth/splash/splash_screen.dart';
import 'package:multimax/app/modules/home/home_binding.dart';
import 'package:multimax/app/modules/home/home_screen.dart';
import 'package:multimax/app/modules/profile/user_profile_binding.dart';
import 'package:multimax/app/modules/profile/user_profile_screen.dart';
import 'package:multimax/app/modules/purchase_receipt/purchase_receipt_binding.dart';
import 'package:multimax/app/modules/purchase_receipt/purchase_receipt_screen.dart';
import 'package:multimax/app/modules/purchase_receipt/form/purchase_receipt_form_binding.dart';
import 'package:multimax/app/modules/purchase_receipt/form/purchase_receipt_form_screen.dart';
import 'package:multimax/app/modules/purchase_order/purchase_order_binding.dart';
import 'package:multimax/app/modules/purchase_order/purchase_order_screen.dart';
import 'package:multimax/app/modules/selling/sales_order/sales_order_binding.dart';
import 'package:multimax/app/modules/selling/sales_order/sales_order_screen.dart';
import 'package:multimax/app/modules/selling/sales_order/form/sales_order_form_binding.dart';
import 'package:multimax/app/modules/selling/sales_order/form/sales_order_form_screen.dart';
import 'package:multimax/app/modules/purchase_order/form/purchase_order_form_binding.dart';
import 'package:multimax/app/modules/purchase_order/form/purchase_order_form_screen.dart';
import 'package:multimax/app/modules/stock_entry/stock_entry_binding.dart';
import 'package:multimax/app/modules/stock_entry/stock_entry_screen.dart';
import 'package:multimax/app/modules/stock_entry/form/stock_entry_form_binding.dart';
import 'package:multimax/app/modules/stock_entry/form/stock_entry_form_screen.dart';
import 'package:multimax/app/modules/delivery_note/delivery_note_binding.dart';
import 'package:multimax/app/modules/delivery_note/delivery_note_screen.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_binding.dart';
import 'package:multimax/app/modules/delivery_note/form/delivery_note_form_screen.dart';
import 'package:multimax/app/modules/packing_slip/packing_slip_binding.dart';
import 'package:multimax/app/modules/packing_slip/packing_slip_screen.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_binding.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_screen.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_binding.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_screen.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_binding.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_screen.dart';
import 'package:multimax/app/modules/todo/todo_binding.dart';
import 'package:multimax/app/modules/todo/todo_screen.dart';
import 'package:multimax/app/modules/todo/form/todo_form_screen.dart';
import 'package:multimax/app/modules/todo/form/todo_form_binding.dart';
import 'package:multimax/app/modules/pricing/item_price/item_price_binding.dart';
import 'package:multimax/app/modules/pricing/item_price/item_price_screen.dart';
import 'package:multimax/app/modules/pricing/item_price/form/item_price_form_binding.dart';
import 'package:multimax/app/modules/pricing/item_price/form/item_price_form_screen.dart';
import 'package:multimax/app/modules/pricing/pricing_rule/pricing_rule_binding.dart';
import 'package:multimax/app/modules/pricing/pricing_rule/pricing_rule_screen.dart';
import 'package:multimax/app/modules/pricing/pricing_rule/form/pricing_rule_form_binding.dart';
import 'package:multimax/app/modules/pricing/pricing_rule/form/pricing_rule_form_screen.dart';
import 'package:multimax/app/modules/item/item_binding.dart';
import 'package:multimax/app/modules/item/item_screen.dart';
import 'package:multimax/app/modules/item/form/item_form_binding.dart';
import 'package:multimax/app/modules/item/form/item_form_screen.dart';
import 'app_routes.dart';
import 'package:multimax/app/modules/batch/batch_binding.dart';
import 'package:multimax/app/modules/batch/batch_screen.dart';
import 'package:multimax/app/modules/batch/form/batch_form_binding.dart';
import 'package:multimax/app/modules/batch/form/batch_form_screen.dart';
import 'package:multimax/app/modules/material_request/material_request_binding.dart';
import 'package:multimax/app/modules/material_request/material_request_screen.dart';
import 'package:multimax/app/modules/about/about_binding.dart';
import 'package:multimax/app/modules/about/about_screen.dart';
import 'package:multimax/app/modules/theme/theme_screen.dart';
import 'package:multimax/app/modules/theme/theme_binding.dart';
import 'package:multimax/app/modules/session_defaults/session_defaults_screen.dart';
import 'package:multimax/app/modules/session_defaults/session_defaults_binding.dart';
import 'package:multimax/app/modules/notification_settings/notification_settings_screen.dart';
import 'package:multimax/app/modules/notification_settings/notification_settings_binding.dart';
import 'package:multimax/app/modules/user_area/user_area_screen.dart';
import 'package:multimax/app/modules/user_area/user_area_binding.dart';
import 'package:multimax/app/modules/stock/reports/batch_wise_balance/batch_wise_balance_binding.dart';
import 'package:multimax/app/modules/stock/reports/batch_wise_balance/batch_wise_balance_screen.dart';
import 'package:multimax/app/modules/stock/reports/item_variant_details/item_variant_details_binding.dart';
import 'package:multimax/app/modules/stock/reports/item_variant_details/item_variant_details_screen.dart';
import 'package:multimax/app/modules/stock/reports/stock_ageing/stock_ageing_binding.dart';
import 'package:multimax/app/modules/stock/reports/stock_ageing/stock_ageing_screen.dart';
import 'package:multimax/app/modules/stock/reports/stock_balance/stock_balance_binding.dart';
import 'package:multimax/app/modules/stock/reports/stock_balance/stock_balance_screen.dart';
import 'package:multimax/app/modules/stock/reports/suppliers_by_item/suppliers_by_item_binding.dart';
import 'package:multimax/app/modules/stock/reports/suppliers_by_item/suppliers_by_item_screen.dart';
import 'package:multimax/app/modules/stock_sheet/items_from_photos_binding.dart';
import 'package:multimax/app/modules/stock_sheet/items_from_photos_screen.dart';

class AppPages {
  static const INITIAL = AppRoutes.LOGIN;

  static final routes = [
    GetPage(
      name: AppRoutes.SPLASH,
      page: () => const SplashScreen(),
      binding: BindingsBuilder(() {
        Get.put<SplashController>(SplashController());
      }),
    ),
    GetPage(
      name: AppRoutes.LOGIN,
      page: () => const LoginScreen(),
      binding: BindingsBuilder(() {
        Get.lazyPut<LoginController>(() => LoginController());
      }),
    ),
    GetPage(
      name: AppRoutes.HOME,
      page: () => const HomeScreen(),
      binding: HomeBinding(),
    ),
    GetPage(
      name: AppRoutes.PROFILE,
      page: () => const UserProfileScreen(),
      binding: UserProfileBinding(),
      transition: Transition.rightToLeft,
    ),
    GetPage(
      name: AppRoutes.USER_AREA,
      page: () => const UserAreaScreen(),
      binding: UserAreaBinding(),
      transition: Transition.rightToLeft,
    ),
    GetPage(
      name: AppRoutes.PURCHASE_ORDER,
      page: () => const PurchaseOrderScreen(),
      binding: PurchaseOrderBinding(),
    ),
    GetPage(
      name: AppRoutes.PURCHASE_ORDER_FORM,
      page: () => const PurchaseOrderFormScreen(),
      binding: PurchaseOrderFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.SALES_ORDER,
      page: () => const SalesOrderScreen(),
      binding: SalesOrderBinding(),
    ),
    GetPage(
      name: AppRoutes.SALES_ORDER_FORM,
      page: () => const SalesOrderFormScreen(),
      binding: SalesOrderFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.PURCHASE_RECEIPT,
      page: () => PurchaseReceiptScreen(),
      binding: PurchaseReceiptBinding(),
    ),
    GetPage(
      name: AppRoutes.PURCHASE_RECEIPT_FORM,
      page: () => const PurchaseReceiptFormScreen(),
      binding: PurchaseReceiptFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.STOCK_ENTRY,
      page: () => const StockEntryScreen(),
      binding: StockEntryBinding(),
    ),
    GetPage(
      name: AppRoutes.STOCK_ENTRY_FORM,
      page: () => const StockEntryFormScreen(),
      binding: StockEntryFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.DELIVERY_NOTE,
      page: () => const DeliveryNoteScreen(),
      binding: DeliveryNoteBinding(),
    ),
    GetPage(
      name: AppRoutes.DELIVERY_NOTE_FORM,
      page: () => const DeliveryNoteFormScreen(),
      binding: DeliveryNoteFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.PACKING_SLIP,
      page: () => const PackingSlipScreen(),
      binding: PackingSlipBinding(),
    ),
    GetPage(
      name: AppRoutes.PACKING_SLIP_FORM,
      page: () => const PackingSlipFormScreen(),
      binding: PackingSlipFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.POS_UPLOAD,
      page: () => const PosUploadScreen(),
      binding: PosUploadBinding(),
    ),
    GetPage(
      name: AppRoutes.POS_UPLOAD_FORM,
      page: () => const PosUploadFormScreen(),
      binding: PosUploadFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.CRM_LEAD,
      page: () => const CrmLeadScreen(),
      binding: CrmLeadBinding(),
    ),
    GetPage(
      name: AppRoutes.CRM_LEAD_FORM,
      page: () => const CrmLeadFormScreen(),
      binding: CrmLeadFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.CRM_DEAL,
      page: () => const CrmDealScreen(),
      binding: CrmDealBinding(),
    ),
    GetPage(
      name: AppRoutes.CRM_DEAL_FORM,
      page: () => const CrmDealFormScreen(),
      binding: CrmDealFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.CRM_TASK,
      page: () => const CrmTaskScreen(),
      binding: CrmTaskBinding(),
    ),
    GetPage(
      name: AppRoutes.CRM_TASK_FORM,
      page: () => const CrmTaskFormScreen(),
      binding: CrmTaskFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.TODO,
      page: () => const ToDoScreen(),
      binding: ToDoBinding(),
    ),
    GetPage(
      name: AppRoutes.TODO_FORM,
      page: () => const ToDoFormScreen(),
      binding: ToDoFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.ITEM_PRICE,
      page: () => const ItemPriceScreen(),
      binding: ItemPriceBinding(),
    ),
    GetPage(
      name: AppRoutes.ITEM_PRICE_FORM,
      page: () => const ItemPriceFormScreen(),
      binding: ItemPriceFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.PRICING_RULE,
      page: () => const PricingRuleScreen(),
      binding: PricingRuleBinding(),
    ),
    GetPage(
      name: AppRoutes.PRICING_RULE_FORM,
      page: () => const PricingRuleFormScreen(),
      binding: PricingRuleFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.ITEM,
      page: () => const ItemScreen(),
      binding: ItemBinding(),
    ),
    GetPage(
      name: AppRoutes.ITEM_FORM,
      page: () => const ItemFormScreen(),
      binding: ItemFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.BOM,
      page: () => const BomScreen(),
      binding: BomBinding(),
    ),
    GetPage(
      name: AppRoutes.BOM_FORM,
      page: () => const BomFormScreen(),
      binding: BomFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.BOM_SEARCH,
      page: () => const BomSearchScreen(),
      binding: BomSearchBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.JOB_CARD_SUMMARY,
      page: () => const JobCardSummaryScreen(),
      binding: JobCardSummaryBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.BOM_STOCK_CUSTOMER_CODE,
      page: () => const BomStockCustomerCodeScreen(),
      binding: BomStockCustomerCodeBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.POS_UPLOAD_DASHBOARD,
      page: () => const PosUploadDashboardScreen(),
      binding: PosUploadDashboardBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.POS_DN_ITEM_RATE,
      page: () => const PosDnItemRateScreen(),
      binding: PosDnItemRateBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.ATTENDANCE,
      page: () => const AttendanceScreen(),
      binding: AttendanceBinding(),
    ),
    GetPage(
      name: AppRoutes.ATTENDANCE_MONTH,
      page: () => const AttendanceMonthScreen(),
      binding: AttendanceMonthBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.MONTHLY_ATTENDANCE_SHEET,
      page: () => const MonthlyAttendanceSheetScreen(),
      binding: MonthlyAttendanceSheetBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.SHIFT_ATTENDANCE,
      page: () => const ShiftAttendanceScreen(),
      binding: ShiftAttendanceBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.EMPLOYEE_HOURS_UTILIZATION,
      page: () => const EmployeeHoursUtilizationScreen(),
      binding: EmployeeHoursUtilizationBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.WORK_ORDER,
      page: () => const WorkOrderScreen(),
      binding: WorkOrderBinding(),
    ),
    GetPage(
      name: AppRoutes.WORK_ORDER_FORM,
      page: () => const WorkOrderFormScreen(),
      binding: WorkOrderFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.JOB_CARD,
      page: () => const JobCardScreen(),
      binding: JobCardBinding(),
    ),
    GetPage(
      name: AppRoutes.JOB_CARD_FORM,
      page: () => const JobCardFormScreen(),
      binding: JobCardFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.BATCH,
      page: () => const BatchScreen(),
      binding: BatchBinding(),
    ),
    GetPage(
      name: AppRoutes.BATCH_FORM,
      page: () => const BatchFormScreen(),
      binding: BatchFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.MATERIAL_REQUEST,
      page: () => const MaterialRequestScreen(),
      binding: MaterialRequestBinding(),
    ),
    GetPage(
      name: AppRoutes.MATERIAL_REQUEST_FORM,
      page: () => const MaterialRequestFormScreen(),
      binding: MaterialRequestFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name: AppRoutes.ABOUT,
      page: () => const AboutScreen(),
      binding: AboutBinding(),
    ),
    GetPage(
      name: AppRoutes.THEME,
      page: () => const ThemeScreen(),
      binding: ThemeBinding(),
      transition: Transition.rightToLeft,
    ),
    GetPage(
      name: AppRoutes.SESSION_DEFAULTS,
      page: () => const SessionDefaultsScreen(),
      binding: SessionDefaultsBinding(),
      transition: Transition.rightToLeft,
    ),
    GetPage(
      name: AppRoutes.NOTIFICATION_SETTINGS,
      page: () => const NotificationSettingsScreen(),
      binding: NotificationSettingsBinding(),
      transition: Transition.rightToLeft,
    ),
    GetPage(
      name: AppRoutes.BATCH_WISE_BALANCE,
      page: () => const BatchWiseBalanceScreen(),
      binding: BatchWiseBalanceBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name:       AppRoutes.ITEM_VARIANT_DETAILS,
      page:       () => const ItemVariantDetailsScreen(),
      binding:    ItemVariantDetailsBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name:       AppRoutes.STOCK_BALANCE,
      page:       () => const StockBalanceScreen(),
      binding:    StockBalanceBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name:       AppRoutes.SUPPLIERS_BY_ITEM,
      page:       () => const SuppliersByItemScreen(),
      binding:    SuppliersByItemBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name:       AppRoutes.STOCK_AGEING,
      page:       () => const StockAgeingScreen(),
      binding:    StockAgeingBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name:       AppRoutes.ITEMS_FROM_PHOTOS,
      page:       () => const ItemsFromPhotosScreen(),
      binding:    ItemsFromPhotosBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
    GetPage(
      name:       AppRoutes.LANDED_COST_VOUCHER,
      page:       () => const LandedCostVoucherScreen(),
      binding:    LandedCostVoucherBinding(),
    ),
    GetPage(
      name:       AppRoutes.LANDED_COST_VOUCHER_FORM,
      page:       () => const LandedCostVoucherFormScreen(),
      binding:    LandedCostVoucherFormBinding(),
      transition: Transition.rightToLeftWithFade,
    ),
  ];
}
