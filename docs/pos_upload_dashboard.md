# POS Upload Dashboard

Answers "which Account Manager brought in the most business, and what do they
sell most?" from POS Upload. One Script Report feeds both places:

- **Desk:** report **POS Upload by Account Manager** (tree, chart, totals).
- **App:** Selling › Reports › **POS Upload Dashboard**
  (`lib/app/modules/selling/reports/pos_upload_dashboard/`), through the
  standard `frappe.desk.query_report.run`.

The Python, JavaScript and installer are in the private `erp-scripts`
repository, `reports/pos-upload-by-account-manager/`.

## Rules

- **Amount** is the sum of `POS Upload.total_amount`. Cancelled uploads are left
  out unless the Status filter asks for them.
- **Customer.** `POS Upload.customer` is free text. The report looks for the
  Customer's ID, then for its ID or Customer Name ignoring case and spacing,
  then for the customer of the Delivery Note whose `po_no` is the upload.
- **Not assigned** holds what is left: `No matching Customer`, or a Customer
  with `Account Manager not set`. It has no rank and comes last. The app warns
  when it is large enough to change first place. Fix the Customer record or the
  upload's customer name and the next run moves the sales.
- **Account Manager** is the one on the Customer **today**. Reassigning a
  customer moves its past sales too.
- **Top item** comes from the upload lines' `item_name`, by `amount` and by
  `stock_qty` (pieces): the two often differ. Names are free text too, so two
  spellings count as two items.
- **Share** is of every upload in the period, also when the Account Manager
  filter shows only some.
- **Currency.** Uploads outside the commonest currency are not added up; the
  report's message says how many.

## Contract

Filters, all optional: `from_date`, `to_date`, `account_manager` (list of
users), `status` (list).

Rows: a manager (`indent` 0, `row_type` `manager` or `unassigned`), then its
customers (`row_type` `customer`, `parent_id` = the manager's `node_id`).

| Field | |
|---|---|
| `node_id`, `parent_id`, `label`, `row_type` | identity |
| `rank`, `customer_count` | managers only |
| `account_manager`, `customer` | user and Customer IDs, null when unknown |
| `total_amount`, `currency`, `share`, `upload_count` | |
| `top_item`, `top_item_amount` | best by amount |
| `top_item_by_qty`, `top_item_stock_qty` | best by pieces |
| `note` | why a customer has no manager |

## Access and rollout

The Report is open to **Sales Manager** and **System Manager**; change it in the
report's Roles table. It reads customers and Delivery Notes itself, so a reader
needs no permission on those. The drawer hides the link when Desk's report list
lacks the report; otherwise the screen explains the refusal.

Install the report on a site **before** releasing the app to it.

Checked on staging on 17 December 2026: every row for three periods (426, 354
and 99 rows) matched a separate calculation from the raw documents.
