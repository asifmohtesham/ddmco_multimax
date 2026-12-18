# POS Upload Dashboard

Answers "which Account Manager brought in the most business, and what do they
sell most?" from POS Upload, how that compares with the period before, how much
rests on a few big customers, and which customers stopped buying. One Script
Report feeds both places:

- **Desk:** report **POS Upload by Account Manager** (tree, chart, totals).
- **App:** Selling › Reports › **POS Upload Dashboard**
  (`lib/app/modules/selling/reports/pos_upload_dashboard/`), through the
  standard `frappe.desk.query_report.run`.

The Python, JavaScript and installer are in the private `erp-scripts`
repository, `reports/pos-upload-by-account-manager/`.

## Rules

- **Amount** is the sum of `POS Upload.total_amount`. Cancelled uploads are left
  out unless the Status filter asks for them.
- **Customer.** An upload's **Linked Customer** (`POS Upload.customer_link`,
  since 18 December 2026) wins. Without one, or on a site without the field,
  the report reads `POS Upload.customer`, which is free text: the Customer's
  ID, then its ID or Customer Name ignoring case and spacing, then the customer
  of the Delivery Note whose `po_no` is the upload.
- **Not assigned** holds what is left: `Linked Customer is not set` (older
  report versions said `No matching Customer`), or a Customer with
  `Account Manager not set`. It has no rank and comes last. The app shows the
  note as the server sends it and warns when the group is large enough to
  change first place. Set the upload's Linked Customer, or the Customer's
  Account Manager, and the next run moves the sales.
- **Account Manager** is the one on the Customer **today**. Reassigning a
  customer moves its past sales too.
- **Top item** comes from the upload lines' `item_name`, by `amount` and by
  `stock_qty` (pieces): the two often differ. Names are free text too, so two
  spellings count as two items.
- **Share** is of every upload in the period, also when the Account Manager
  filter shows only some.
- **Currency.** Uploads outside the commonest currency are not added up; the
  report's message says how many.

### Comparison with the period before

Every manager and customer row carries the amount of the period before, the
change and the change in percent; the summary has the totals.

- **Like with like.** A calendar month, quarter or year, or the part of one up
  to To Date, compares with the same days of the one before: 1 January to
  today against the same days last year, this month to date against the same
  days last month, last month against the whole month before it (1–31 March
  against 1–28 February). Any other range compares with as many days just
  before it. A To Date after today counts as today, so a part period never
  meets a whole one.
- **Which unit.** 1–17 January fits a month and a year. The filter
  `compare_by` (`Month`, `Quarter`, `Year`) says which; without it the
  smallest that fits wins. The app sends it from the period chip: This
  month and Last month → Month, This quarter → Quarter, This year → Year.
  Dates picked by hand send none.
- **New.** Nothing in the period before shows **New**, never a percentage.
- **No data is no growth.** POS Upload data starts on the date of the first
  upload (19 June 2025 on live). When the period before starts earlier, there
  is no comparison at all and the summary says why; nothing is shown as new
  or as growth. So "This year" in 2026 has no comparison, while a month from
  August 2025 has one.
- **What is compared.** The same statuses and currency, and the manager on the
  Customer today, for both periods. A manager's figure before includes
  customers who bought nothing this period; a manager with nothing this period
  has no row, but is in the summary's total before. All time has no
  comparison.

### Reliance on big customers

- Each manager row has `top10_share`: the percent of the manager's sales from
  its 10 biggest customers in the period. The app shows it only when the
  manager has more than 10 customers (otherwise it is always 100%). "Not
  assigned" has none.
- The summary has the share of the 10 biggest customers in all sales of the
  period, and how many customers there were, whatever managers the filter
  shows.

### Targets

Targets are ERPNext's own **Sales Person targets**; the dashboard only reads
them.

- **Who.** Account Manager (a User) → the Employee whose User ID it is → the
  enabled Sales Person with that Employee. A manager with no such chain, or a
  Sales Person without target rows, has no target, and nothing is shown.
- **What.** The Sales Person's **Targets** rows without an Item Group (POS
  Upload lines carry no item group to match). Each row is one Fiscal Year's
  Target Amount, spread over its months by the row's Target Distribution
  (mandatory on v16). A month only partly in the period counts by its days,
  and the period ends today at the latest, so month to date has the target
  of the days so far.
- **Shown.** Manager rows get `target_amount` and `target_achieved` (percent
  of the target reached by the POS Upload amount); the summary totals the
  managers shown that have a target. A manager with a target and no sales in
  the period still gets a row, at 0%. Without From Date (All time) there is
  no target.
- **Setting up.** Per Account Manager: make sure their Employee has their
  User ID, create a Sales Person under the root with that Employee, and add a
  Targets row per fiscal year with Target Amount and a Target Distribution
  (Monthly Distribution; equal months need percentages that add up to 100).
  No target figures existed on 17 December 2026: one of the ten Account
  Managers on live had no active Employee then.
- **Checked** on staging with temporary Sales Persons and distributions,
  against a hand calculation for 5 periods (whole month, part month, a To Date
  after today, the year so far, across a fiscal-year boundary), then deleted.
  On live the rows only gained the two null fields.

### Stopped buying

The filter `view` = `Stopped Buying` turns the report into one row per customer
who bought before and has had **no POS Upload for 3 months** (filter
`inactive_months`): the last upload is on or before To Date (today when empty,
never later than today) minus those months. Rows hold the last upload date,
days since, the amount and count of every upload up to To Date, and the
Account Manager on the Customer today; largest past amount first. From Date is
not used. Customers are matched as above, so a free-text name that matches no
Customer appears with its note and may be a misspelling of a customer who is
still buying.

## Contract

Filters, all optional: `from_date`, `to_date`, `account_manager` (list of
users), `status` (list), `compare_by`, `view` (`Account Managers`, the
default, or `Stopped Buying`), `inactive_months` (default 3).

**Backward compatible.** Without `view` the rows are those of the first
version with fields added; app 2.77.0 and older read them unchanged (checked on
live: every first-version field identical before and after). Those releases
treat a row with no `parent_id` as a manager, so the second view is only sent
when asked for.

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
| `previous_amount`, `change_amount`, `change_percent` | null without a comparison; `change_percent` null when the amount before is 0 |
| `is_new` | 1: something now, nothing before |
| `top10_share` | managers only |
| `target_amount`, `target_achieved` | managers only; null without a Sales Person target |

The summary (`report_summary`) entries the app reads have a `key`:

| `key` | |
|---|---|
| `previous_period` | `value` = total before, `from_date`, `to_date`, `change_amount`, `change_percent`; without a comparison `from_date` is null and `value` says why |
| `top10_share` | `value` = percent, `customer_count` |
| `target` | only when a manager shown has a target: `value` = target, `achieved_amount`, `achieved_percent`, `manager_count` |
| `stopped_since` | Stopped Buying: `cutoff_date`, `as_of_date`, `months` |

Stopped Buying rows (`row_type` `stopped`, no parent): `node_id`, `label`,
`customer`, `account_manager`, `account_manager_name`, `last_upload_date`,
`days_since`, `total_amount`, `upload_count`, `currency`, `note`.

## App

- A switch at the top: **Account managers** or **Stopped buying**. The period
  chips and dates belong to the first; Stopped buying always looks back from
  today, with the Account Manager and Status filters.
- The summary card shows the change against the period before, with the
  dates, or why there is none, and the top 10 customers' share.
- Manager cards and customer tiles show the change (green up, red down,
  "New"); manager cards show the target and percent reached when there is
  one. Fields can hide the change (**Change %**), the target and the top 10
  share.
- Stopped buying lists each customer with Account Manager, past amount,
  uploads, last upload and days since; the end of the list totals the past
  amounts. Search finds a customer or a manager.
- A server whose report predates Stopped Buying gets a message asking for it
  to be updated, never the manager rows as customers.

## Access and rollout

The Report is open to **Sales Manager** and **System Manager**; change it in the
report's Roles table. It reads customers and Delivery Notes itself, so a reader
needs no permission on those. The drawer hides the link when Desk's report list
lacks the report; otherwise the screen explains the refusal.

Install the report on a site **before** releasing the app to it.

Checked on staging on 17 December 2026: every row for three periods (426, 354
and 99 rows) matched a separate calculation from the raw documents.

Second version (comparison, top 10 share, Stopped Buying) installed on staging
and live on 17 December 2026. On both, a separate calculation from the raw
documents matched every row for 11 comparison windows (including a part
month, a part quarter, a February month end, a To Date after today, `compare_by`
Year, and periods before the data starts) and 3 Stopped Buying cases. A copy
of the live Report from before is kept in `erp-scripts`.

**Targets** come from ERPNext's Sales Person targets (owner's choice,
17 December 2026); see Targets above. None are entered yet.
