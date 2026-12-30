# Packing Slip data in the POS Upload and Delivery Note overviews

Analysis, 23 December 2026. Phases 1 and 2 (Desk) are live since 23 December 2026
(`erp-scripts`). Phase 3 (the app) is in app 2.85.0; section 7.1
says how it works.

**Question.** How can Packing Slips show, at a glance, what is packed and in which
cases, on the Delivery Note's "POS Upload against Delivery Note" dialog, the Desk
POS Upload form, and the matching app screens?

**Evidence labels**

- **[Live]**: read from `erp.multimax.cloud` with GET requests on 23 December 2026
  (ERPNext 16.60.0, Frappe 16.60.2), signed in as a privileged user.
- **[Code]**: read in this repository, in `erp-scripts` `origin/main`, or in
  ERPNext's `version-15` and `version-16` branches. Not run.
- **[Assumed]**: not checked.

## 1. Recommendation

1. Add **Packed Qty** and **Cases** to each POS line, and one summary line:
   `Packed 192 of 192 · 2 cases`.
2. Calculate both when the screen opens, from the Packing Slip rows. Store nothing
   new on POS Upload or Delivery Note.
3. Join a slip row to its Delivery Note row by `dn_detail`, then to the POS line by
   the **Delivery Note row's** Invoice Serial Number.
4. Show draft slips separately, as **In draft slips**. Without this the figure
   reads 0 for most of the packing work (section 3.1).
5. Leave weight out until someone records it. No slip has a weight today.
6. Build the Desk dialog first. It needs one Client Script change and no app
   release.

## 2. What data exists

### 2.1 The join

```
POS Upload.name ──────────── Delivery Note.po_no
POS Upload Item.idx ──────── Delivery Note Item.custom_invoice_serial_number
Delivery Note Item.name ──── Packing Slip Item.dn_detail
Packing Slip.delivery_note ─ Delivery Note.name
```

Packing Slip Item also has its own `custom_invoice_serial_number`, and Packing Slip
has `custom_po_no`. Both are copies and both can be wrong or empty, so use neither
as the join.

| Check on submitted slips **[Live]** | Result |
|---|---|
| Slip rows | 33,189 |
| Rows without `dn_detail` | 0 |
| `dn_detail` not found on any Delivery Note | 2 |
| Item or Delivery Note differs across the join | 0 |
| Slip row's Invoice Serial Number differs from its Delivery Note row's | 50 |
| Lines that look over-packed when joined by the slip's own serial | 63 |
| Delivery Note rows over-packed when joined by `dn_detail` | 1 |
| Slips with an empty `custom_po_no` although the note has a KA-/ML- upload | 715, on 201 notes, the latest from 27 September 2025 |

### 2.2 Fields

| DocType | Useful fields | State **[Live]** |
|---|---|---|
| Packing Slip | `from_case_no`, `to_case_no`, `docstatus` | Filled. All 6,822 submitted slips hold exactly **one** case; no range has been used |
| Packing Slip | `net_weight_pkg`, `gross_weight_pkg`, `gross_weight_uom` | **0 on every submitted slip** |
| Packing Slip | total quantity | Being added in another session; its fieldname is not settled |
| Packing Slip Item | `qty`, `dn_detail` | Filled |
| Packing Slip Item | `stock_uom` (label "UOM") | Empty on 17,741 of 33,189 submitted rows. There is no `uom` field |
| Delivery Note Item | `packed_qty` | Filled by ERPNext from **submitted** slips only |
| Delivery Note Item | `weight_per_unit` | 0 on every row |

`packed_qty` is not always right on old notes. It differs from the sum of the slips
on 839 rows of 47 notes, nearly always because it is 0. There are no differences on
notes created since June 2026.

### 2.3 What the server already enforces

- A slip can be saved only while its Delivery Note is a draft. **[Code]**
- A slip row cannot exceed what is still unpacked, counting submitted slips only.
  Two drafts can therefore cover the same goods; the second is refused when it is
  submitted. **[Code]**
- Overlapping case numbers are refused against submitted slips only, so two drafts
  can share a number. **[Code]**
- Cancelling a Delivery Note cancels its submitted slips. **[Code]**
- Two live Server Scripts guard the Delivery Note's submit: `Validate Packed Qty on
  Submit` (every row fully packed, except Buckles and Loops) and `Delivery Note
  validates POS Upload Qty` (lines match the POS Upload). **[Live]**

So a submitted note from the current process is fully packed. There the new
information is **which cases**. On a draft it is **how far along** packing is.

## 3. What shapes the design

### 3.1 Slips stay draft until packing ends

Of the 80 notes with two or more slips created since 23 November 2026, 68 had no
slip submitted before the last one was created, judging by each slip's last-modified
time **[Live]**. During packing,
`packed_qty` is therefore usually 0. For example, MAT-DN-2026-01347 has 480 of
1,560 in three draft slips and a `packed_qty` of 0.

### 3.2 Stranded drafts must not count

241 draft slips belong to 93 Delivery Notes that are already submitted. They can
never be submitted. Count drafts only while the note is itself a draft. **[Live]**

### 3.3 Buckles are not packed as rows

Since 17 September 2026 the only unpacked rows on submitted, packed notes are
Buckles (723) and Loops (5) **[Live]**. The dialog already leaves Buckles, Loops and
Tags out of DN Qty. Packed Qty must leave out the same rows, or belts would never
look complete.

### 3.4 Many cases per line, many lines per case

About 9% of packed lines (1,164 of 12,471) span two or more cases; the highest is
77. About 60% of packed notes have two slips or fewer; the largest has 104. **[Live]**
Case numbers need compact ranges (`1–4, 7`), and the per-line counts do not add up
to the total.

### 3.5 What the app showed before phase 3

All **[Code]**, up to app 2.84.0. None of these were reproduced on a device.

| Screen | Before | Problem |
|---|---|---|
| POS Upload form, item card | Progress bar "n Packed / n DN Qty", a case chip, expandable slip rows, a case filter | Adds draft and submitted slips together, including stranded drafts |
| Same | Case chip | Shows the first slip only, and reads "Cases 1 – 1" for one case |
| Same | Progress bar | Missing when the slip's `custom_po_no` is empty |
| POS Upload form, banner | "2 Packing Slips · 8 / 8 items packed" | A line counts as packed when any slip mentions it, even partly |
| POS Upload form, loading | One request per slip, plus the list | Up to 105 requests |
| Delivery Note form, line card | A Packed Qty chip from `packed_qty` | Reads 0 while slips are drafts; no cases |

## 4. Calculation rules

Write these once as a pure function with no Desk calls, like the dialog's
`pos_check_compute`, and mirror it in Dart with the same test cases.

1. **Which Delivery Note.** The submitted, non-return note whose `po_no` is the POS
   Upload; else the draft one. No POS Upload has two submitted outbound notes today
   **[Live]**. If one ever does, say so instead of adding them up, as the app's
   resolver does.
2. **Which slips.** Submitted slips count as **Packed**. Draft slips count as **In
   draft slips**, only while the note is a draft. Cancelled slips never count.
3. **Per Delivery Note row.** Sum slip `qty` by `dn_detail`.
4. **UOM.** Slip `qty` is in the Delivery Note row's `uom`. Convert it in the same
   proportion the dialog uses for that row: `line_qty(row) × slip_qty ÷ row.qty`.
   This matters only in principle: all 40,743 Delivery Note rows are in Nos. If the
   dialog reports "Check UOM" for a row, show a dash for packed.
5. **Per POS line.** Sum the rows with that Invoice Serial Number, leaving out
   Buckles, Loops and Tags exactly as DN Qty does. If the note holds only such
   rows, count them.
6. **Target.** Compare Packed with **DN Qty**, not POS Qty. DN against POS already
   has its own Difference column.
7. **Cases of a line.** The distinct case numbers of the slips holding its rows. A
   slip from 3 to 6 gives 3, 4, 5, 6. Its `qty` is the total for the slip, not per
   case, so never multiply it by the number of cases.
8. **Total cases.** The distinct numbers across the note. Do not use the highest
   number: 39 notes have gaps **[Live]**.
9. **Weight, once recorded.** Add `gross_weight_pkg` per `gross_weight_uom`. If some
   slips have none, show "18.4 Kg (3 of 5 cases weighed)". Never show 0 Kg.

### Packing status

| Status | Shown as | When | Colour |
|---|---|---|---|
| Not packed | not started | Nothing in any slip | grey |
| Packing | in draft | Not fully packed, but something is in draft slips | red |
| Part packed | packed (of the DN Qty) | 0 < Packed < DN Qty, nothing in drafts | blue |
| Packed | Packed | Packed = DN Qty | blue |
| Over | Over DN Qty | Packed + In draft slips > DN Qty | red |

The colours are Frappe's own since the redesign of 23 December 2026: a draft
Packing Slip is red and a submitted one blue, so a quantity in draft slips is red
and a packed quantity blue. Over is red as well and always carries its words.

Check Over first. The dialog's **Status** column keeps its current meaning (DN
against POS); packing colours only the Packed Qty figure.

### Edge cases

| Case | Behaviour |
|---|---|
| Submitted note without slips (old notes) | "No packing slips", not "Not packed" |
| `dn_detail` matches no row | Leave out of the lines; note "1 slip row matches no Delivery Note row" |
| `packed_qty` differs from the slips | Trust the slips |
| User may not read Packing Slip | Packed Qty from `packed_qty`; hide Cases |
| Two draft slips share a case number | Count it once and flag it |
| Amended note | Its old slips are cancelled and `packed_qty` is not copied, so it starts at zero |
| Return note | Show no packing |
| MX-/KX- uploads (Stock Entry) | Show no packing; Packing Slip needs a Delivery Note |
| Unsaved edits on the Delivery Note | New rows have no slips yet, so they show Not packed |

## 5. Mock-ups

### 5.1 Desk: comparison dialog

The real figures of the attached example (MAT-DN-2026-01350, **[Live]**):

```
● POS Upload KA-2026-04198 against Delivery Note MAT-DN-2026-01350         ✕

(All 8 POS lines are matched.)  (Packed 192 of 192 · 2 cases)

 #  Item                      UOM  POS Qty  DN Qty  Difference  Packed Qty  Cases  Status
 1  WALLETS MTR HQ            Nos       24      24           0          24  1      Matched
    #1 1004612, #2 1004609
 2  WALLETS MTR               Nos       48      48           0          48  1      Matched
 3  WALLETS PU                Nos       48      48           0          48  2      Matched
 4  CARD CASE COW NATURAL     Nos       24      24           0          24  2      Matched
 …
    Total                              192     192           0         192  2 cases

 ▸ Cases: Case 1 · 72 Nos · MAT-PAC-2026-04976    Case 2 · 120 Nos · MAT-PAC-2026-04977
```

During packing (MAT-DN-2026-01347, **[Live]**, 23 December):

```
(Packed 0 of 1,560 · 480 in draft slips · 3 cases)

 #  DN Qty   Packed Qty          Cases
 4     240   0  (240 in draft)   1
 5     240   0  (120 in draft)   2
 6     120   0  (120 in draft)   3
 7     288   0                   –
```

The dialog grows from `large` to `extra-large` to fit two more columns.

### 5.2 Desk: POS Upload form

A section above the items, not new grid columns. Grid columns would need stored
fields that go stale, or virtual fields on a table the Tally import rebuilds.

```
┌ Packing ────────────────────────────────────────────────────────────┐
│ Packed 192 of 192 · 2 cases             Delivery Note MAT-DN-2026-01350 │
│ ████████████████████████████████████████████████████████████ 100%   │
│ ▾ Lines                                                             │
│   1 WALLETS MTR HQ            24 / 24   Case 1                      │
│   2 WALLETS MTR               48 / 48   Case 1                      │
│   3 WALLETS PU                48 / 48   Case 2                      │
└─────────────────────────────────────────────────────────────────────┘
```

Start with Lines closed when everything is packed, open otherwise. Hide the section
when there is no Delivery Note.

### 5.3 App: POS Upload form

> The layout has changed since: `pos_upload_form.md`.

The same layout as today, with corrected figures:

```
Details   ▣ Packed 480 of 1,560 · 3 cases            (replaces "items packed")

Items     ┌───────────────────────────────────────┐
          │ (5) ITEM NAME                       ⌄ │
          │ ▓▓▓▓▓▓░░░░░░  0 packed · 120 in draft │
          │ of 240 Nos                            │
          │ [#5]  [▣ Case 2]                      │
          └───────────────────────────────────────┘
          a line in several cases:  [▣ 4 cases: 1–4]
```

### 5.4 App: Delivery Note form

```
┌─────────────────────────────────────────────┐
│ #15  ITEM NAME                              │
│ POS Qty 840   DN Qty 840   Packed Qty 0     │
│ In draft slips 840          Cases 1–4       │
└─────────────────────────────────────────────┘
```

Add the same summary line above the list. Tapping Cases opens the note's Packing
Slips.

## 6. Reading the data

One request returns the slips with their rows:

```
GET /api/resource/Packing Slip
  fields:  name, docstatus, from_case_no, to_case_no,
           items.dn_detail, items.qty
  filters: delivery_note = <note>, docstatus < 2
  limit_page_length: 0
```

- **v16:** worked on the live site: 13 rows in 0.46 seconds. **[Live]**
- **v15:** `db_query.py` has the same `items.<field>` handling. **[Code]**
- It returns one record per slip row, so header values repeat. Count a slip's
  weight or total once, not once per row.
- Test it as an ordinary user before relying on it; only a privileged user was
  tried.

The Desk dialog already has the Delivery Note rows. The POS Upload form first finds
the note by `po_no`, then reads its rows.

### Permissions **[Live]**

| Role | POS Upload | Delivery Note | Packing Slip |
|---|---|---|---|
| Sales User, Stock Manager | read | read | read |
| Sales Manager, Stock User - Custom | read | **no** | read |
| Stock User | **no** | read | read |
| Delivery Dispatcher | read | read (since 23 December 2026) | read (since 23 December 2026) |
| Accounts User, Delivery User, Delivery Manager | **no** | read | **no** |

These are the roles' own rights; people usually hold several. All 10 users with
Delivery Dispatcher could already read slips through another role; the role itself
now has read access too. In Desk, check `frappe.model.can_read('Packing Slip')` first, so a
user without access gets no error pop-up.

### v15 and v16

Packing Slip's quantity fields, status rules and `packed_qty` updates are the same
in both. The differences are rounding (v15 rounds the remaining quantity to the
field's precision) and list sort order, so always pass `order_by`. **[Code]**

## 7. Plan

| Phase | What | Where | App release |
|---|---|---|---|
| 1 (live) | Packed Qty, Cases and summary in the dialog; the same summary in the draft strip under the header | `erp-scripts`: Client Script `Delivery Note-Variant Of` | No |
| 2 (live) | Packing section on the POS Upload form | `erp-scripts`: `pos-upload-delivery/scripts/pos-upload.js` | No |
| 3 (app 2.85.0) | Corrected figures and cases on both app forms, one request instead of one per slip | App | Yes, MINOR |

- Phases 1 and 2 are separate Client Scripts and cannot share code, so the pure
  function is copied into both. Keep one test file that runs against both copies.
- Both live scripts matched `erp-scripts` `origin/main` on 23 December **[Live]**.
  Compare again before applying, and try staging first.
- Nothing here depends on the new Packing Slip total. Once it exists, the per-case
  list can use it; the per-line figures still need the rows.

### Fix before anyone records weights

`PackingSlipItem.fromJson` reads `weight_uom` as a number, but it is a UOM name. The
first slip row with a weight UOM would make the app fail to open that slip. It is
harmless today only because every `weight_uom` is empty. **[Code]**

### Found on the way, not part of this work

`fetchRelatedPackingSlips` in the app's Packing Slip form loads the note's other
slips without their rows, so the form's "Remaining" and "Packed" figures appear to
ignore them. ERPNext still refuses over-packing against submitted slips. **[Code]**
Fixed in 2.90.1: see 7.4.

### 7.1 Phase 3 in the app

| Part | File |
|---|---|
| Calculation, the same rules as the Desk scripts | `lib/app/data/models/packing_overview.dart` |
| The request | `PackingSlipProvider.getSlipRows` |
| Loading and refreshing for a form | `lib/app/shared/pos_upload/packing_slip_loader.dart` |
| Packing card | `lib/app/shared/pos_upload/packing_widgets.dart` |
| Stages of the order (7.5) | `lib/app/data/models/order_progress.dart` |
| Order Progress card, and the two bars of a line (7.5) | `lib/app/shared/pos_upload/progress_widgets.dart` |
| Delivery Note line card | `lib/app/shared/pos_upload/item_group_card.dart` |

- **Keep the rules in step.** `test/unit/packing_overview_test.dart` repeats the
  Desk cases (`delivery-note-pos-check/tests/run.cjs`) one by one. Change both.
- **One request per Delivery Note**, as in section 6, plus the item, name and
  country of each row for the expanded card and the export. A site without
  `custom_country_of_origin` is asked again without it.
- **Permissions.** A 403 is not an error: `packed_qty` is shown, without cases or
  draft figures. Any other failure shows "Packing Slips could not be read" in the
  banner.
- **Refresh.** `PackingSlipProvider.notifyChanged` tells open forms that a slip of
  their note was created, saved, or found changed on a reload. Pull to refresh reads
  again; on a Delivery Note with unsaved rows it reads only the slips.
- **DN Qty on the Delivery Note form** now follows Desk: in the line's stock UOM and
  without Buckles, Loops and Tags. The Pending and Completed filters use it too.
  A straps line with missing or different buckles is not Completed: its card has the
  orange pill "Check Buckles" and it counts as Pending, as Desk counts it as Missing.
- **The POS Upload export** takes its rows by `dn_detail` as well, so slips without
  `custom_po_no` are included, and stranded drafts are not.
- Returns, and MX-/KX- uploads (Stock Entry), show no packing.
- **Differs from Desk:** with several draft notes for one upload, the app shows the
  latest; Desk shows no packing.

#### Presentation since the redesign (23 December 2026)

The app follows the Desk section's redesign. The calculation did not change.

- **Packing card** (`PackingSummaryBanner`, both forms), since 26 December 2026
  with the pills of the Desk forms in place of one status pill: "120 in draft" red,
  "24 of 264 packed" blue, "120 not started" grey, then "2 Cases" and the bar in
  three parts. "Over DN Qty" (red) comes first when a line is over. "Not started" is
  counted line by line, so a line that is over does not hide one that is short.
  When the slips cannot be read it says "not packed", as they may hold drafts.
  Without slips the card says only "No Packing Slips".
- **Lines of both forms**: since 7.5 the two bars of `LineProgressBars`.
- **Linked note on the POS Upload**: "Delivery Note: MAT-DN-…" with a Draft or
  Submitted pill, in place of "Draft Delivery Note: …".
- **Items tab of the POS Upload**: chips "On Delivery Note N", "Not on Delivery
  Note N" and "All N", shown only when the lines split both ways. The tab opens on
  the lines that are on the note; the others fold into one row, "Not on the
  Delivery Note · N lines", which opens them. A search looks through all lines. The
  list ends with "End of list" and the totals of the three quantities and the cases.
- **Title Case** for labels, pills and chips; sentence case for running phrases.
- **Not in the app:** Variant Of under the line's name. A POS Upload line has no
  item of its own; its items are the Delivery Note rows, listed when the card is
  opened. Ref Code is a field of the line and shows under the name by default.

### 7.2 The picking limit of a POS Upload line

The item sheets of the Delivery Note and the Stock Entry (MX-, KX-) limit a row by its
POS Upload line. **Goods, Buckles, Loops and Tags each have the line's quantity to
themselves** (`PackingOverview.sharesLimit`): a line for 6 takes 6 belts, 6 buckles,
6 loops and 6 tags, in any order. All rows of other groups are the goods and share one
limit. Batch and rack stock still limit the row as well.

- **Allow Full** goes past the limit. Switching it rechecks the quantity already typed.
- The limit is the same before the first goods are on the document. DN Qty differs
  there: a document of nothing but parts counts them all together as the goods, in Desk
  and in the Server Script `Delivery Note validates POS Upload Qty`.
- The server does not limit parts beside goods, so this check is the app's own.
- The app does not compare the item with the line's name. Goods put on a line that sells
  buckles are limited by its quantity, also when its buckles are complete.
- Delivery Note: rows are added up in the line's stock UOM, and a saved row on an
  overfull line may keep its quantity (to change its rack) or go down. Stock Entry: the
  quantities are added up as entered.
- A new row takes its item group from the scanned Item, so it is known as a part before
  the document is saved.
- The Stock Entry line card counts the goods only, as Desk's Validate does.
- Linking a POS Upload to a Sales Order note (`SoPick.overAllocatedLines`) still counts
  every row on the line together.

History: until 2.85.0 the Delivery Note counted parts and goods together, and a full line
had no limit at all; from 2.85.1 to 2.86.0 parts beside goods had no line limit. The Stock
Entry counted them together until 2.86.0.
Tests: `test/unit/delivery_note_line_limit_test.dart`,
`test/unit/stock_entry_line_limit_test.dart`.

### 7.3 Straps and buckles that do not match

A draft Delivery Note shows "Straps 240, buckles 200. They must match before packing."
on the card of a line that has both, in different quantities, and "Straps 600, no buckles.
Add the same quantity of buckles." on a line with straps and no buckles at all. A line
with belts needs no buckles and gets no warning. It only informs: the row can still be
saved and the note submitted. Quantities are compared as entered, without converting units.

Only the first case also blocks packing (`isSerialStrapBuckleUnbalanced` in
`ps_serial_balance.dart`). Straps without buckles can still be packed: 134 of the 911
submitted straps lines from 1 September to 26 December 2026 had none. The Desk Validate
dialog follows the same rule since 26 December 2026: such a line says Check Buckles, not
Matched (`erp-scripts` `delivery-note-pos-check/`).

### 7.4 The limit in the Packing Slip form

The item sheet takes no more than what is left of its Delivery Note row
(`PackingSlipFormController.bsMaxQty`). **Null means no row is linked, so no limit; 0
means nothing is left.** Until 2.90.0 both were 0, so scanning a fully packed item opened
a sheet that took any quantity.

- Scanning or tapping a fully packed row opens no sheet: "BELT (Serial #1): all 6 are
  already packed." A scan first moves on to another serial that has room.
- When a row is edited, its own quantity does not count as packed.
- A quantity over the limit is refused with the reason under the field.

**Remaining = DN Qty − the note's other slips − this slip**, matched by `dn_detail`. Other
slips are drafts and submitted ones, never cancelled ones. Until 2.90.0 they were loaded
without rows and counted as 0, so two drafts could each take the same goods.

- The rows come from `PackingSlipProvider.getSlipRows` through `PackingSlipLoader`, as on
  the other two forms. This slip is left out of them by name: its own rows come from the
  form, which may be ahead of the server.
- Scan, tap, edit, the serial choices, PS Qty, the row's "156 / 312", Pending and Completed
  and the sheet's Used / Pending all use that number. PS Qty takes other slips by the Delivery
  Note row they pack, as their rows are read without a serial.
- Since 2.91.1, Used / Pending count only rows that share the POS Upload line's quantity with the item: the
  goods together, and buckles, loops and tags each on their own, as the Delivery Note's
  picking limit does. They follow the quantity typed, also while it is refused.
- The message names them: "all 312 are already packed, 156 of them in other Packing Slips."
- **Read again** when the form opens or reloads and after a slip of the note is saved in this
  app. There is no polling, so two people packing at the same moment can still overlap. A sheet
  that is open takes over the new limit; the quantity typed is kept and refused if too high.

| Other slips | What the user gets |
|---|---|
| Loading | A line says they are being checked. A scan or tap waits, 8 seconds at most, then opens the sheet with "Remaining: up to …" |
| No permission (403) | A line says that drafts are not counted. Packing goes on with "up to" |
| Failed | The same, with Retry |
| Refresh failed | The last figures stay, with "may be out of date" and Retry |

Without the rows, the Delivery Note row's own `packed_qty` stands in: it counts submitted slips
only. Packing is never blocked, because ERPNext still refuses more than the submitted slips
leave; only an overlap with another draft can then slip through.

Tests: `test/unit/packing_slip_fully_packed_test.dart`,
`test/unit/packing_slip_other_slips_test.dart`.

### 7.5 Order Progress and the two bars of a line (since 2.91.0)

> On the POS Upload form the Order Progress card is now in Details, the Packing card in
> Packing, and the two bars of a line show when the line is opened: `pos_upload_form.md`.

The app's version of the Desk display (live 29 December 2026; its rules are in the
`erp-scripts` README, "Progress on both forms"). `test/unit/order_progress_test.dart`
repeats the Desk cases. Change both.

**Order Progress card**, on the POS Upload form above the Packing card, and on the Delivery
Note form as the first row of the list, with the Packing card below it, so that both scroll
away and leave the screen to the lines.

- Stages: Pending, Delivery Note, Packing, To Deliver, Out for Delivery, Delivered,
  Completed. MX- and KX- orders: Pending, Stock Entry, Completed.
- One bar with a part per stage, and a row for each stage that has something to say. Red
  while its document is a draft, blue once submitted.
- Percent by quantity, line by line, never more than the line. 100 only when complete, never
  0 once started. A strap without its buckle counts half.
- Packing is measured against the whole order while the note is a draft, against DN Qty once
  it is submitted.
- "Next" says what to do; a contradiction between the order's status and its Delivery Note is
  a warning instead.
- While something is loading or cannot be read, its stage says so, and there is no "Next".
- Out for Delivery comes from the history (`get_docinfo`): "Picked up", or "Not recorded".
- Not shown for returns, cancelled notes and notes without a POS Upload.
- From 600 px wide, a tablet or a phone on its side, the card names all stages next to each
  other (`OrderStepper`) instead of the bar and rows, on both forms.
- On a phone on its side the Delivery Note form keeps its header collapsed
  (`collapseWhenShort` of `DocTypeFormHeader`, below 480 px high), or the card would be hidden
  behind the scan field. Its content stays clear of the navigation bar and the camera at the
  sides. Tests: `test/widget/delivery_note_landscape_test.dart`.

**Two bars per line** (`LineProgressBars`) in place of the status, the percentage circle and
the packed figures. Above each bar (`BarCaption`) the document stands on the left and the
figures on the right: "Delivery Note" and "390 of 480 · 81%", "Packing Slips" and "300 of 480 ·
63%". Desk names both once in the table's heading; a phone has no heading, as its bars stand
below each other. "Submitted Packing Slips" when the slips cannot be read. Pills only for problems (Missing, Short by, Over by, Check UOM, Check Buckles, over DN
Qty) and cases ("Case #2" red, "✓ Case #1" blue; with the quantity when there are several).
On the Delivery Note a tap on the second bar opens its Packing Slips.

- The Stock Entry of an MX-/KX- order is now read as in Desk: a Material Issue that is not
  cancelled, a submitted one first.
- The Delivery Note row of the timeline uses the figures of the card. It used the note's own
  total before, which counts buckles, loops and tags.
- **Differs from Desk:** the app does not count how many submitted Delivery Notes there are,
  it says "Several Delivery Notes".

## 8. Decisions (23 December 2026)

| # | Question | Decision |
|---|---|---|
| 1 | Show draft slips as a separate "in draft" figure? | Yes |
| 2 | Will gross weight be recorded per case? | No. Weight and phase 4 are dropped |
| 3 | Show case counts on the POS Upload list too? | Store nothing on POS Upload; read from the Delivery Note and Packing Slips |
| 4 | Delete the 241 stranded draft slips? | Wanted, but not if it breaks the number sequence. Deleting them would leave gaps, so they stay; the figures ignore them |
| 5 | Give Delivery Dispatcher its own read access to slips and Delivery Notes? | Yes, read only. Live since 23 December 2026 |

## 9. Not verified

- Nothing was run on v15, on staging, or as an ordinary user.
- Phase 3: the app's calculation and the Desk script gave the same result, line by
  line, for six live notes (one draft, five submitted, four with stranded drafts).
  Both forms were opened on a Pixel 7 in the light theme, on one submitted and one
  draft note. Dark theme, small screens, large text and a user without slip access
  were covered by widget tests only.
- The live dialog was read back from the ERP but not opened in Desk by the author.
- Why `packed_qty` is 0 on the older notes was not investigated.
- The live figures are a snapshot from 23 December 2026.
