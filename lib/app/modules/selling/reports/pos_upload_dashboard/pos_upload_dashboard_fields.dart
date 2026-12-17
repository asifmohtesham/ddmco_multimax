import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';

const posUploadDashboardFields = ReportFieldsDefinition(
  id: 'pos_upload_dashboard',
  sections: [(id: 'details', title: 'Account managers and customers')],
  alwaysShown: 'Rank, name, total amount, notes and totals always show.',
  fields: [
    ReportField(
      key: 'share',
      column: (fieldname: 'share', label: 'Share'),
      section: 'details',
      defaultVisible: true,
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
  ],
);
