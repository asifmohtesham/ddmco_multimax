import 'package:multimax/app/data/models/pos_upload_model.dart';

/// The line under the POS Upload's Customer field: which Customer record the
/// imported name stands for, or that none does yet.
///
/// Null when there is nothing to add: the link is the imported name itself,
/// or the site has no `customer_link` field.
({String text, bool warning})? posUploadCustomerNote(PosUpload upload) {
  if (upload.customerUnmatched) {
    return (
      text:
          'No Customer record matches this name. A Sales Manager can set '
          'Linked Customer on this POS Upload in Desk.',
      warning: true,
    );
  }
  final link = upload.customerLink;
  if (link == null || link == upload.customer.trim()) return null;
  return (text: 'Customer record: $link', warning: false);
}
