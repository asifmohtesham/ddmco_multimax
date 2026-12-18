import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';

const posUploadDashboardFields = ReportFieldsDefinition(
  id: 'pos_upload_dashboard',
  sections: [
    (id: 'details', title: 'Account managers and customers'),
    (id: 'stopped', title: 'Stopped buying'),
  ],
  alwaysShown:
      'Rank, name, total amount, last POS Upload, notes and totals always '
      'show.',
  fields: [
    ReportField(
      key: 'share',
      column: (fieldname: 'share', label: 'Share'),
      section: 'details',
      defaultVisible: true,
    ),
    ReportField(
      key: 'change',
      column: (fieldname: 'change_percent', label: 'Change %'),
      section: 'details',
      defaultVisible: true,
      hint: 'Against the period before',
    ),
    ReportField(
      key: 'target',
      column: (fieldname: 'target_amount', label: 'Target'),
      section: 'details',
      defaultVisible: true,
      hint: "From ERPNext's Sales Person targets",
    ),
    ReportField(
      key: 'upload_count',
      column: (fieldname: 'upload_count', label: 'POS Uploads'),
      section: 'details',
      defaultVisible: true,
    ),
    ReportField(
      key: 'customer_count',
      column: (fieldname: 'customer_count', label: 'Customers'),
      section: 'details',
      defaultVisible: true,
    ),
    ReportField(
      key: 'top10_share',
      column: (fieldname: 'top10_share', label: "Top 10 Customers' Share"),
      section: 'details',
      defaultVisible: true,
    ),
    ReportField(
      key: 'top_item',
      column: (fieldname: 'top_item', label: 'Top Item by Amount'),
      section: 'details',
      defaultVisible: true,
    ),
    ReportField(
      key: 'top_item_by_qty',
      column: (fieldname: 'top_item_by_qty', label: 'Top Item by Qty'),
      section: 'details',
      defaultVisible: true,
    ),
    ReportField(
      key: 'account_manager_name',
      column: (fieldname: 'account_manager_name', label: 'Account Manager'),
      section: 'stopped',
      defaultVisible: true,
    ),
    ReportField(
      key: 'days_since',
      column: (fieldname: 'days_since', label: 'Days Since'),
      section: 'stopped',
      defaultVisible: true,
    ),
  ],
);
