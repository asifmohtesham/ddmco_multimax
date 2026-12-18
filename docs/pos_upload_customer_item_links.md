# POS Upload: Linked Customer, and a line's Items

POS Upload is imported from Tally. `customer` (POS Upload) and `item_name`
(POS Upload Item) hold Tally's own text and stay free text: they are the evidence,
and every importer, webhook, print format and released app version reads them.
Beside `customer` the site has `customer_link` (Linked Customer, permlevel 1), a
Link to Customer, empty while no Customer matches the imported name.

It is not mandatory, so an upload whose customer is unknown still imports. The
ERP fills it. By hand, only a Sales Manager or System Manager may
set Linked Customer, since it decides whose sales an upload counts as. The server-side source,
rules, runbook and rollback are in the private `erp-scripts` repository,
`pos-upload-links/`.

## How the ERP fills them

Customer, first rule that applies: the text is a Customer ID; it is one
Customer's ID or Customer Name ignoring case and spacing; other uploads with the
same imported name are linked to exactly one Customer. The one-off backfill of
existing uploads also took the customer of the upload's Delivery Note (`po_no`).
Never by similar names.

## A line's Items

There is no Item field on a POS line. One line is often delivered as several
Items (on live, 2026-12-18, two thirds of the lines with Delivery Note rows had two
or more), so a line's Items are the Delivery Note / Stock Entry / Packing Slip rows
whose Invoice Serial Number (`custom_invoice_serial_number`) is the line's `idx`.
The POS Upload form already reads them that way. A single `item_code` on POS Upload
Item was live from 2026-12-17 to 2026-12-18 and was taken off.

`ref_code` (Ref Code, the customer's own code) is not the Item Code. Since
2026-12-18 it cannot be edited: it is read-only in Desk, and the ERP refuses a
save that changes it on an existing line. A re-import that replaces the lines
brings its new codes. The app only reads it.

A Delivery Note counts for the delivery workflow when its customer is the Linked
Customer, or, while there is none, the imported name (as before). So an ML-/KA-
upload whose name matches no Customer needs Linked Customer set before its
Delivery Note moves it on.

## In the app

- `PosUpload.customerLink`, `customerUnmatched` (the site has the field and it is
  empty) and `deliveryCustomer` (the link, else the imported name)
  (`lib/app/data/models/pos_upload_model.dart`).
- The POS Upload list asks for `customer_link` with the other list fields; a site
  without it rejects the request once and the app asks without it for the rest of
  the session (`ApiProvider.getPosUploadList`, as for `total_stock_qty`).
- A new Delivery Note from a POS Upload (Delivery Note list, home fulfilment) is
  for `deliveryCustomer`. Before, it took the imported name, so an upload whose
  name is not a Customer ID failed with "customer not found".
- The POS Upload form shows under Customer which record the name stands for when
  they differ, or a warning that none matches and where to fix it
  (`posUploadCustomerNote`).

Released versions keep working: they read the text fields, which are unchanged,
and never write the link. The list's Customer filter still filters the
imported name.

## Fixing an unmatched upload

Desk, POS Upload list, filter "Linked Customer" *is not set*. A Sales Manager or
System Manager opens one and sets Linked Customer; a save that changes only the
link is allowed in any status. Later imports with the same name are linked on
their own.
