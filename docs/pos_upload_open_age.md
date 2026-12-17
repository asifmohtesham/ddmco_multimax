# POS Uploads open too long

A quick way to see POS Uploads that have been open too long, in the app and in
Desk. Both only show uploads; neither changes a status.

## Rules (app and Desk alike)

- **Open**: any status but Delivered, Completed or Cancelled. A blank status
  counts as Pending.
- **Age**: whole days from the upload's `date` to today.
- **Listed** when the age is more than the chosen number of days. The default,
  **30 days**, was chosen as a starting point, not agreed as a business rule;
  change `PosUploadOpenAge.defaultDays` (app) and the report filter default
  (Desk) together if it moves.
- **Oldest first** (`date asc`).
- **Count and total amount** cover every matching upload, never only a loaded
  page.

## App: quick filter on the POS Upload list

No new screen. The status chip row starts with **Open > 30 days**.

- Tapping it turns the filter on: the list asks the server for
  `status not in (Delivered, Completed, Cancelled)` and `date < today − N`,
  sorted oldest first. Tapping it again turns it off and brings back the sort
  in use before.
- It combines with the other filters (status chip, customer, date range,
  search). The filter sheet keeps it when its own filters are applied; Clear
  all removes it.
- While it is on:
  - the header shows a chip **Open > N days**: tap it to pick 7, 14, 30, 60 or
    90 days (or turn it off), or its × to remove it;
  - the loaded-row count is replaced by a bar with the **count and total
    amount of every match**. The app gets them from one extra request for the
    matching uploads' `total_amount` only (`PosUploadProvider.getAmountRows`,
    `limit_page_length: 0`) and adds them up. While that loads it shows a
    spinner; if it fails it says the total is not available. It never shows
    the sum of the loaded page;
  - each card shows the upload's age and amount (`45 days · 1,234.00`)
    instead of the time of the last change.
- Amounts are shown without a currency, as elsewhere in the list: POS Uploads
  are in the company currency. If uploads in other currencies ever appear,
  the app's total would add them up; the Desk report does not (below).

### Server calls (v15 and v16)

Only `GET /api/resource/POS Upload` with plain filters, fields and
`order_by`, which both versions accept. The total is summed in the app rather
than with an SQL `SUM`: v16 refuses SQL functions written as strings
(`count(name) as n` → "SQL functions are not allowed as strings"), and its dict
form (`{"SUM": "total_amount"}`) is newer than v15.

The quick filter's server filters use their own keys (`open_age_status`,
`open_age_date`) holding full Frappe tuples, so they never replace the list's
`status` and `date` filters. `open_older_than_days` in `activeFilters` is the
app's own key and is never sent.

### Code

- `lib/app/modules/pos_upload/pos_upload_open_age.dart`: rules, cutoff, age,
  totals.
- `PosUploadController`: `openAgeDays`, `setOpenAge`, `toggleOpenAge`,
  `queryFilters`, `openAgeTotals`.
- `widgets/pos_upload_open_age_bar.dart`: the totals bar and the days picker.
- `widgets/pos_upload_status_filter_bar.dart`: the chip.
- Tests: `test/unit/pos_upload_open_age_test.dart`,
  `test/widget/pos_upload_open_age_filter_test.dart`.

## Desk: Script Report "Open POS Uploads by Age"

Filters *Open longer than (days)* (default 30) and *Status* (open statuses).
Columns POS Upload, Date, Age (Days), Status, Customer, Total Amount; summary
with the count, total amount and oldest age. Rows come from `frappe.get_list`,
so each user sees only the uploads they may read. Roles: everyone who reads POS
Upload. Source, installer and check script: erp-scripts
`reports/open-pos-uploads-by-age/` (see
[`erp_scripts_repository.md`](erp_scripts_repository.md)).

A saved list filter could not do this: Desk filters have no "older than N
days from today" and no age column, and the list view has no total.

## Rollout

- 2026-12-17: report added on staging and live and checked against the raw
  documents (same uploads, order, ages, count and total) at several day
  limits. Live had **0** uploads open longer than 30 days that day.
- App: quick filter committed, not released.
