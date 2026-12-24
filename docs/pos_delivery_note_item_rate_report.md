# POS and Delivery Note Item Rate — Report Implementation Guide

> **Scope:** This is a **backend (ERPNext Desk) artifact**, not Flutter code. It
> lives on the Frappe instance (`erp.multimax.cloud`) as a no-app **Script Report**
> plus a **Client Script**. Because Desk artifacts are not under source control,
> this document and the code in the private `erp-scripts` repository
> (`reports/pos-and-delivery-note-item-rate/`) are the reproducible source — recreate the report from
> here if it is ever lost, migrated, or needs to be rebuilt on another instance.

The report bridges `POS Upload Item.ref_code` (the customer's own item code) to the
ERPNext `Item.item_code`, using submitted **Delivery Notes as the evidence**. It was
built to ease a one-off backfill: mapping new customer codes into
`Item` → **Customer Items** (`Item Customer Detail`), which are entered **manually**
after reviewing the report. There is no write-back / Apply feature by design.

- **Report name:** `POS and Delivery Note Item Rate`
  (formerly `Customer Code Backfill (POS Upload to Delivery Note)`)
- **Report type:** Script Report · **Is Standard:** No · **Module:** Stock
- **Ref DocType:** POS Upload

---

## 1. Prerequisites

| Requirement | Detail |
|---|---|
| Server-side scripts enabled | `server_script_enabled = 1` in `site_config.json` (needed for non-standard Script Reports). |
| Custom field | `Delivery Note Item.custom_invoice_serial_number` must exist and be populated — it carries the source `POS Upload Item.idx`. |
| Link field | `Delivery Note.po_no` must hold the source `POS Upload.name`. |
| Roles | Grant the report to whichever roles need it (read-only; no writes performed). |
| System Manager | Required to create the Report + Client Script and (if renaming) to Duplicate/Delete. |

---

## 2. The join model

A POS Upload is the source of a Delivery Note. Each upload **line** resolves to a DN
**line**, which supplies the ERPNext `item_code`; the DN supplies the `customer`.

```
POS Upload  ──(name = po_no)──▶  Delivery Note
   │ item (idx)                      │ item (custom_invoice_serial_number = idx)
   ▼                                 ▼
POS Upload Item.ref_code   →   Delivery Note Item.item_code + DN.customer
                           →   proposed (item_code, customer, ref_code) triple
```

- **Parent join:** `Delivery Note.po_no = POS Upload.name` (submitted DNs only, `docstatus = 1`).
- **Line join:** `Delivery Note Item.custom_invoice_serial_number = POS Upload Item.idx`
  (positionally sound on real data — verified).
- **Mapping target:** `Item Customer Detail`, keyed on the **full triple**
  `(item_code, customer_name, ref_code)`. The relationship is **many-to-many**: one
  customer may hold several `ref_code`s on one item, and one `ref_code` may map to
  several items. `icd.name IS NULL` ⇒ the triple is not yet recorded ("New").

> **Field gotchas** (confirmed on the live instance):
> - POS Upload date field is **`date`** (not `posting_date`).
> - POS Upload Item quantity field is **`quantity`** (not `qty`); code field is **`ref_code`**.
> - Upload `item_name` (customer's loose description) legitimately differs from the DN's
>   matched `item_name` — that naming gap is *why* the mapping is needed, not a join error.

---

## 3. Status classification

One row per `(upload line, mapped item_code)`. Status is computed in Python:

| Status | Condition | Row colour |
|---|---|---|
| **New** | has `ref_code`, DN line found (`item_code` present), triple **not** in `Item Customer Detail` | green |
| **Already mapped** | the exact triple already exists (hidden unless *Include Mapped Codes*) | — |
| **No delivery line** | has `ref_code` but the serial join produced no `item_code` | amber |
| **No code** | upload line has no `ref_code` (only shown when *Has Customer Code* is off) | — |

---

## 3a. Item Image and Variant Of columns

Column order: Status, Customer Code, **Item Image**, Item Code, **Variant Of**,
Item Group, then the rest as before.

| Row key | Column | Value |
|---|---|---|
| `item_image` | Item Image, Data, width 90 | The item's **current** `Item.image` as an absolute URL. A relative `/files/…` or `/private/files/…` path gets the site URL; an `http(s)` value is unchanged. |
| `variant_of` | Variant Of, Data, width 130 | `Item.variant_of`: the template of the row's item. Desk shows it as a link to the template. |

Both are empty when the row has no item ("No code" / "No delivery line").
`item_image` is also empty when the item has no image, and `variant_of` when the item is not a variant. Statuses, row order and all other keys are unchanged.

Exported files carry the image URL in the Item Image column; `=IMAGE()` in Google Sheets
or Excel shows the picture. This works for public images only: a spreadsheet cannot sign
in to load `/private/files/`. The Desk summary banner says so.

Variant Of is a Data column, not a Link, on purpose. Frappe checks a user's Item User
Permissions against one Item Link column, the last one, and that must stay Item Code.

---

## 4. Filters

| Filter | Type | Effect |
|---|---|---|
| POS Upload | MultiSelectList | `pu.name IN (...)` |
| From Date / To Date | Date | `pu.date` range |
| Customer Group | MultiSelectList → Customer Group | `cust.customer_group` is a chosen group or a group under one |
| Customer | MultiSelectList → Customer | `dn.customer IN (...)` |
| Item Group | MultiSelectList → Item Group | `it.item_group` is a chosen group or a group under one |
| Variant Of (`variant_of`) | MultiSelectList → Item with `has_variants = 1` | `it.variant_of IN (...)`: only variants of the chosen templates |
| Include Mapped Codes | Check (default off) | when off, hides "Already mapped" rows |
| Has Customer Code | Check (default off) | when on, restricts to non-empty `ref_code` (drops "No code") |

> The Customer / Customer Group / Item Group / Variant Of filters match **LEFT-JOINed** columns, so
> selecting any of them implicitly drops rows that have no delivery/item to match against
> ("No code" / "No delivery line" disappear). This is intended when narrowing to a group.
>
> Item Group and Customer Group are **tree (nested-set) doctypes**. A chosen group stands
> for itself and every group under it: the script reads the chosen groups' `lft`/`rgt` and
> matches every group inside those ranges. A name that is not a group matches nothing.
> (Before 23 December 2026 the match was the exact group only.)

### Linked filters

Two pairs of filters depend on each other, in Desk and in the app: **Customer Group ↔
Customer** and **Item Group ↔ Variant Of**. In each pair the group filter comes first.

| | Customer Group ↔ Customer | Item Group ↔ Variant Of |
|---|---|---|
| A member's groups | the customer's `customer_group` | the `item_group` of the template's **variants** |
| Member list, with groups chosen | customers in those groups and their sub-groups | templates whose **own** `item_group` is one of those groups or sub-groups |
| Group list, with members chosen | the members' groups and the groups above them | the same |
| Groups change | chosen customers outside them are removed | chosen templates with no variant in them are removed |

- **Why the variants' groups.** The report filters on the item group of the variant on the
  row. On 23 December 2026, 71 of 5,474 templates on the live site had variants in a group
  other than the template's own. The template list can only be filtered by a field of the
  template, so it uses the template's own group; the group list and the removal use the
  variants' groups, which is what the report matches.
- **Removal.** When a group is added or removed and some groups remain, a chosen member
  that can no longer return a row is taken out of its filter, and the user is told which:
  a line under the list in the app, an orange alert in Desk. Removing a member never
  removes a group. In the app, Run Report shows "Checking filters…" and waits while the
  check reads from the server (6 seconds at most). In Desk the check waits until the
  group list is closed, because Frappe reports every tick in the list as a change.
- **Unknown is kept.** Nothing is removed unless both the members' groups and the group
  tree were read: without the tree a member of a sub-group, which the report does match,
  would look as if it were outside. A member the server says nothing about (a template
  with no variants) is kept too. A list is narrowed with what is known: without the tree,
  by the exact chosen groups; without the members' groups, not at all.
- **Reads.** The app: `GET /api/resource/<Group DocType>` (`name` and the parent field,
  every row) once for a sheet, and `GET /api/resource/Customer` (`name`,
  `customer_group`) or `GET /api/resource/Item` (`variant_of`, `item_group`, grouped by
  both) for the chosen members. Desk: the same through `frappe.client.get_list`. Both
  forms work on v15 and v16.
- **Code.** App: `pos_dn_linked_filters.dart` (tree, matching, stale members) and
  `widgets/pos_dn_item_rate_filter_sheet.dart`. Desk: the `ccb` object in
  `client_script.js`, with `client_script.test.js` (run with `node`) in `erp-scripts`.
- **Desk `on_change`.** The two group filters have `on_change`, so Frappe does not refresh
  the report for them: `ccb.group_changed` calls `frappe.query_report.refresh(true)` itself.
  The `true` matters: without it a report saved with its own filters runs those instead.

---

## 5. Implementation steps (Desk UI, no custom app)

### 5a. Create the Report

1. **New → Report.**
2. **Report Name:** `POS and Delivery Note Item Rate`
3. **Ref DocType:** `POS Upload` · **Report Type:** `Script Report` · **Is Standard:** `No` · **Module:** `Stock`.
4. Leave the **Filters** child table empty — filters are declared in the Client Script's
   `filters` array (which overrides the child table).
5. Paste the script from [§6](#6-report-script-python) into **Query / Script** and **Save**.
6. Add roles under **Roles** as needed.

### 5b. Create the Client Script

1. **New → Client Script.**
2. **Script Type:** `Report` · **Reference Report:** `POS and Delivery Note Item Rate`.
3. Paste the script from [§7](#7-client-script-javascript) and **Save**.

### 5c. Renaming (if ever needed)

The **Report** doctype has `allow_rename` off — there is **no Rename** in its menu. To
rename: **Duplicate** → set the new title on the copy → **Delete** the old report. Then
**you must update two things or the report loses its filters/colouring/banner**:

- the Client Script key `frappe.query_reports["<new title>"]`, and
- the Client Script's **Reference Report** link.

---

## 6. Report Script (Python)

> Paste into **Report → Query / Script**. RestrictedPython sandbox: **no `import`, no
> `.format`** — use f-strings and `frappe.db.sql(query, params, as_dict=True)`; set
> `data = (columns, rows)`.

The deployed source is [`reports/pos-and-delivery-note-item-rate/report_script.py`](https://github.com/asifmohtesham/erp-scripts/tree/main/reports/pos-and-delivery-note-item-rate/report_script.py) in the private `erp-scripts` repository.

---

## 7. Client Script (JavaScript)

> Paste into a **Client Script** with **Script Type = Report** and **Reference Report**
> set to this report. The `frappe.query_reports["..."]` key **must equal the report title
> exactly** or filters, colouring, and the banner will not load.

The deployed source is [`reports/pos-and-delivery-note-item-rate/client_script.js`](https://github.com/asifmohtesham/erp-scripts/tree/main/reports/pos-and-delivery-note-item-rate/client_script.js) in the private `erp-scripts` repository.

---

## 8. Column-freeze colouring — why the MutationObserver

frappe-datatable virtual-scrolls, and **column freeze, sort, resize, and filter all
rebuild cell DOM nodes**, dropping any injected colour classes. An earlier scroll-only
listener repainted on scroll but not on freeze, so colours vanished until the next scroll.
The fix is a single **`MutationObserver` on `.datatable`** observing **`childList`/`subtree`
only** (not `attributes`, so `paint()`'s own `classList` writes cannot retrigger it → no
loop), rAF-debounced, bound once via a `dataset` guard. It repaints on every cell recreation.

---

## 9. Operational gotchas

- **`MAX_JOIN_SIZE`.** Running unfiltered (no POS Upload / date filter and *Has Customer Code* off)
  scans all POS Upload Items across the unindexed `po_no`/serial joins, which can trip
  MariaDB's `MAX_JOIN_SIZE` in a raw `mariadb` CLI session (`SET SQL_BIG_SELECTS = 1` clears
  it). Frappe's own DB session has big-selects on, so the report itself is fine — but keep a
  filter applied for speed.
- **Read-only.** The report never writes. Customer codes are transcribed manually into
  `Item` → **Customer Items** after review. (A System-Manager Apply button was designed and
  then dropped by request.)
- **Sandbox.** No `import`, no `.format()`; parameterise every value (`%(name)s`) — never
  f-string user input into SQL.

---

## 10. Related backend context

- The initial `POS Upload Item.ref_code` values were themselves backfilled from a customer-code
  CSV via a one-off `bench console` script, matching strictly by **voucher + line `idx`**
  (not by item — the same `item_name` can carry different codes per line). 419 values written,
  0 mismatches.
- Reference data model: `Item Customer Detail` (child of Item) — link field is `customer_name`,
  code field is `ref_code`; **multiple rows per (Item, Customer)** are allowed.

---

## Mobile: Item Image and Variant Of

Item Image and Variant Of are entries in the report's **Fields** sheet, shown by default.

- **Item Image** shows or hides the thumbnail on each row.
- **Variant Of** adds a `Variant Of: <template>` line under the item
  code, only on rows whose item is a variant. The text search matches the template code.
- **Tapping that line opens the template item.** Tapping elsewhere on the row still
  opens the row's own item.
- The **Variant Of filter** in the filter sheet searches template items only
  (`has_variants = 1`, disabled items left out) by item code or name, and is sent as `variant_of`, a list of
  item codes.

The app works with the older report script too. It looks for the fieldname in the
`columns` list of the response, never at the row values:

| | Column sent | Column not sent (older script) |
|---|---|---|
| `item_image` | Uses the row value; no extra request | Fetches the images with `getItemImages`, as before. The Fields entry stays, because the app still shows thumbnails |
| `variant_of` | Shown, searchable, can be grouped by | Not in the Fields sheet after a run, not on the rows, not offered in Group by or in the filter sheet |

An older script ignores the `variant_of` filter without an error, and only its columns
show that. So the filter is offered before the first run, when the app cannot know yet.
If that run returns no `variant_of` column, the app removes the filter and its chip and
shows "Variant Of filter removed": the rows on screen are not narrowed by it. The filter
then stays hidden until a run returns the column. A failed run changes nothing.

Code: `posHasColumn` and `posFieldsFor` in `pos_dn_item_rate_fields.dart`;
`absoluteImages`, `attachImages`, `offersVariantOfFilter` and `_dropIgnoredVariantOf`
in `pos_dn_item_rate_controller.dart`.

## Mobile: Group-by

The Flutter report screen supports client-side two-level grouping (primary +
optional secondary) over the fetched rows — by Item Group, Customer, Customer
Group, Variant Of, POS Item Name, or Rate. Rows without a value go in the last
group ("—"). Headers show value + row count + summed POS/DN
qty (qty only, never rate). Logic lives in
`lib/app/modules/selling/reports/pos_dn_item_rate/pos_dn_grouping.dart` (pure,
unit-tested); the server report and status are unchanged.
