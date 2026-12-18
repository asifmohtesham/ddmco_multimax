# POS Upload: Customer and Item links

POS Upload is imported from Tally. `customer` (POS Upload) and `item_name`
(POS Upload Item) hold Tally's own text and stay free text: they are the evidence,
and every importer, webhook, print format and released app version reads them.
Beside them the site has two Link fields:

| DocType | Field | Points at | Empty when |
|---|---|---|---|
| POS Upload | `customer_link` (Linked Customer, permlevel 1) | Customer | no Customer matches the imported name yet |
| POS Upload Item | `item_code` (Item Code) | Item | no single Item is evidenced (common: a Tally item is often a product line delivered as several Items) |

Neither is mandatory, so an upload whose customer or item is unknown still
imports. The ERP fills them. By hand, only a Sales Manager or System Manager may
set Linked Customer, since it decides whose sales an upload counts as. The server-side source,
rules, runbook and rollback are in the private `erp-scripts` repository,
`pos-upload-links/`.

## How the ERP fills them

Customer, first rule that applies: the text is a Customer ID; it is one
Customer's ID or Customer Name ignoring case and spacing; other uploads with the
same imported name are linked to exactly one Customer. The one-off backfill of
existing uploads also took the customer of the upload's Delivery Note (`po_no`). Item: the upload's Delivery Note rows for
the line (`custom_invoice_serial_number` = the line's `idx`, components left out)
carry one Item, or the line's `ref_code` is an Item Customer Detail code of the
upload's Customer naming one Item. Never by similar names.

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
  empty), `deliveryCustomer` (the link, else the imported name) and
  `PosUploadItem.itemCode` (`lib/app/data/models/pos_upload_model.dart`).
- The POS Upload list asks for `customer_link` with the other list fields; a site
  without it rejects the request once and the app asks without it for the rest of
  the session (`ApiProvider.getPosUploadList`, as for `total_stock_qty`).
- A new Delivery Note from a POS Upload (Delivery Note list, home fulfilment) is
  for `deliveryCustomer`. Before, it took the imported name, so an upload whose
  name is not a Customer ID failed with "customer not found".
- The POS Upload form shows under Customer which record the name stands for when
  they differ, or a warning that none matches and where to fix it
  (`posUploadCustomerNote`).
- Item cards offer Item Code in the Fields picker (off by default).

Released versions keep working: they read the text fields, which are unchanged,
and never write either link. The list's Customer filter still filters the
imported name.

## Fixing an unmatched upload

Desk, POS Upload list, filter "Linked Customer" *is not set*. A Sales Manager or
System Manager opens one and sets Linked Customer; a save that changes only the
links is allowed in any status. Later imports with the same name are linked on
their own.
