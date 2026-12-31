# Screen redesign: chosen layouts and Flutter plan

Status: layouts chosen on 27 December 2026; POS Upload changed from Action dock to Stage
track on 29 December 2026. Steps 0 (shared dock) and 1 (CRM Lead) are in 2.92.0, step 2
(POS Upload) is in 2.93.0, and step 5 (Packing Slip) is in 2.95.0; the others have
not been started. In section 3, questions 4 and 7 are settled, 5 is settled for Packing Slip, and
the rest are open.

Six screens were prototyped in Frappe Sketch with three layouts each. The prototypes are
private (sign in to Sketch as the owner), use made-up data, and are a design reference only:
they are Vue, so nothing is copied into the app.

## 1. Chosen layouts

| Screen | Layout | Prototype | Not chosen |
|---|---|---|---|
| Home | **Do next** | [multimax-home](https://sketch.frappe.io/u/asifmohtesham/multimax-home) | Scan dock, Tabbed |
| POS Upload form | **Stage track** | [multimax-pos-upload](https://sketch.frappe.io/u/asifmohtesham/multimax-pos-upload) | Action dock, Case board |
| Delivery Note form | **Checklist** | [multimax-delivery-note](https://sketch.frappe.io/u/asifmohtesham/multimax-delivery-note) | One at a time, By rack |
| Packing Slip form | **Case and rest**, since joined with Checklist | [multimax-packing-slip](https://sketch.frappe.io/u/asifmohtesham/multimax-packing-slip) | Checklist, One at a time |
| Stock Entry form | **Two lanes** | [multimax-stock-entry](https://sketch.frappe.io/u/asifmohtesham/multimax-stock-entry) | One step at a time, Take then put |
| CRM Lead form | **Call card** | [multimax-crm-lead](https://sketch.frappe.io/u/asifmohtesham/multimax-crm-lead) | Tabs and dock, One timeline |

The layouts were chosen on the prototype sessions' recommendations, except Stage track, which
the user chose over the recommended Action dock. The CRM Lead form in 2.92.0 has all three of its
layouts, with Call card as the default. The Packing Slip form got Case and rest and
Checklist, as the user asked on 29 December 2026, and one layout from both, Combined, the day after. Of the six, only Stage track has been tried on a phone,
and none with a scanner, so each step below ends with a device check.

## 2. Rules for every step

- **No function is lost.** A prototype that leaves something out is a gap in the prototype,
  not a decision. Section 5 says where each missing function goes.
- **Layout first, logic unchanged.** Controllers, scan routing, caps, batch age, permissions
  and server calls stay as they are unless a step says otherwise.
- **Theme.** Colours come from `AppColors` and `context.scheme`, under the contrast rules in
  `CLAUDE.md`. Prototype hex values and the `Simulate scan` button are not carried over.
- **Bottom bars** clear the system navigation bar and stay above the keyboard. The form
  scaffolds use `resizeToAvoidBottomInset: false`, so a docked bar has to handle the keyboard inset itself.
- **Async controls** use `AsyncFilledButton` / `AsyncIconButton`.
- **Lists** keep the scrollbar and the end-of-list marker.
- **v15 and v16** both work. No step needs a new server method.
- **One screen per branch and release.** Each is a `feat:`, so a MINOR version.

## 3. Decisions needed

| # | Question | Blocks | Suggested answer |
|---|---|---|---|
| 1 | May a Delivery Note be submitted in the app? Today it stays draft and is submitted in Desk (`sales_order_delivery_flow.md`). | Nothing; Submit is left out until answered | No. Keep Desk submit |
| 2 | May a Packing Slip be submitted in the app? The form has no Submit today. | Nothing; same | No, until question 1 is a yes |
| 3 | The backup card is always first on Home (`backup_monitor.md`). Do next puts a failed backup in the work list and a healthy one near the bottom. | Home | Failed: first row under Now. Healthy: card lower down |
| 4 | Does Call card apply to deals too? Leads and deals share `CrmRecordFormScreen`. | Nothing now | **Settled by 2.92.0: leads only.** Deals keep the tabs |
| 5 | Do forms without a Details tab become the standard? `doctype_form_view_conventions.md` prescribes Details and Items tabs. | Delivery Note, Packing Slip, Stock Entry | Yes for these three (POS Upload keeps its Details tab); update that document in the first of them. **Done for Packing Slip:** Details are in its ⋮ menu |
| 6 | Do `Quick Create` columns and manager-first ordering go? Do next replaces both. | Home | Yes |
| 7 | Does POS Upload get a slim pinned bar and a progress track that shrinks on scroll? Without them the next action scrolls away and the list starts low. Both are in the prototype since 29 December 2026. | Nothing now | **Agreed on 29 December 2026: yes** |

## 4. Order of work

| Step | Work | Depends on |
|---|---|---|
| 0 | Shared bottom dock: **done in 2.92.0** | None |
| 1 | CRM Lead: **in 2.92.0**, device check left | 0 |
| 2 | POS Upload: **in 2.93.0**, part of the device check left | None |
| 3 | Delivery Note | 0, question 5 |
| 4 | Stock Entry | 0, question 5 |
| 5 | Packing Slip: **released in 2.95.0**; Combined, with the case and the note in sections of their own, in 2.97.0, Item Image on the case rows and a full-width note list in 2.98.0, nested fields with labels that can be hidden in 2.99.0, the Fields sheet (`fields_sheet.md`) in 2.100.0, real scanner check left | None |
| 6 | Home | Questions 3 and 6 |

CRM went first because it is self-contained and newly released, so habits were not set.
POS Upload came second: it mostly rearranged actions and rows that already existed. The scanning
forms are next. Packing Slip was meant to be the last of them because it adds case switching, but
the user asked for it first. Home is last: everybody
uses it, and it needs the most new data.

## 5. Plan per screen

### Step 0: shared bottom dock (done in 2.92.0)

- `FormBottomDock` in `lib/app/modules/global_widgets/form_bottom_dock.dart`: surface fill, top
  border, and room for the keyboard and the system navigation bar. Give it to
  `Scaffold.bottomNavigationBar`. It takes one `child`; all CRM lead layouts use it.
- **With a scan field:** put `BarcodeInputWidget(isDocked: true)` inside `child`, as
  `PackingSlipDock` does; do not write a second scan field.
- **Tests:** the CRM lead tests cover light, dark and large text; `packing_slip_layouts_test.dart`
  covers an open keyboard and the navigation bar inset.

### Step 1: CRM Lead (in 2.92.0, device check left)

- **What was built:** all three prototype layouts, not only Call card. Each user picks one
  under ⋮ > Change layout on a lead, or Account > Lead screen; it is kept on the phone, and
  Call card is the default. `crm_module.md`, section "Lead layouts", describes them and is
  the document to keep up to date.
- **Call card as planned:** next follow-up, last note, then rows that open Activity, Notes,
  Tasks and Details, with Call, WhatsApp and Note docked. After a call it asks "How did it
  go?", then "When next?". Choosing a time saves, and so does "No follow-up".
- **Partial failure:** the call log, note and follow-up are saved in that order, and Try again
  sends only what failed. An answered call finishes the task that was due; otherwise the task
  moves. The user can change this.
- **Deals** keep their tabs and their own outcome sheet.
- **Still to do:** try all three layouts on the Pixel 7 as an ordinary user, against a server.
  2.92.0 was checked with automated tests and rendered screens only.

### Step 2: POS Upload, Stage track (in 2.93.0, part of the device check left)

`pos_upload_form.md` describes what was built and is the document to keep up to date.

- **Checked on the Pixel 7** on 29 December 2026, on the testing server: orders in every status,
  scrolling, search, dark mode, most actions and a refused one.
- **Still to do on a phone:** Pick up, Delivery Return, Complete, an ordinary user, large text,
  and an iPhone.

The prototype is older than 2.91.0, which put an Order Progress card and two bars per line on
this form (`packing_slip_overviews_analysis.md`, 7.5). Stage track takes their place and uses
their data. The full Order Progress card stays, but only in the Details tab.

- **Layout:** a progress track of the order's stages, then a "Next step" card with the main
  action, then Items, Packing and Details tabs. The card is titled "Status" once the upload is
  Completed or Cancelled. No bottom dock, so step 0 is not needed here.
- **Track:** drawn from `controller.orderProgress` (`OrderProgress.stages`), with its fills and
  colours. Do not work out stages again: that model is the twin of the Desk scripts. There are
  seven stages for ML- and KA- orders and three for MX- and KX-, not the prototype's six, and
  Delivery Note and Packing can both be current. The count is `step` of `stages.length`.
- **"Next step" card:** `OrderProgress.warning` when there is one, else `next`, above the
  server's actions. While something is loading or cannot be read there is no `next`, and the
  card says what is missing instead of guessing.
- **What the old card also says** must stay reachable: each stage's state, percent, quantities,
  cases and time, and "Picked up" or "Not recorded". Built: the Order Progress card in the
  Details tab. The track itself is not tappable. Since then the track is vertical on a narrow
  screen and says each stage's state itself (`pos_upload_form.md`).
- **Items:** a DN / Draft / Packed table in POS line order, with search. Its figures come from
  the same `PackingLine` as the bars. Problem pills (Missing, Short by, Over by, Check UOM,
  Check Buckles, over DN Qty) stay visible on the row. Built: `LineProgressBars`, with its
  percentages, case pills and "Straps without buckles count half", is in the opened line.
- **Packing tab:** the packing summary, the linked document and the cases.
- **On scroll (agreed, question 7):** once the track scrolls off, it
  stays under the header as one line (36 px). Once the card scrolls off too, that line becomes
  a 56 px bar with the status, a short track and the main action only; the other actions stay
  in the card. No button when there is no main action. The tabs stay pinned under the bar, so
  about 185 px of the screen is fixed while scrolling. An action refused from the bar scrolls
  back to the notice at the top.
- **Files:** `pos_upload/form/pos_upload_form_screen.dart`, split into widgets under
  `pos_upload/form/widgets/` first, as its own commit with no visible change;
  `shared/pos_upload/progress_widgets.dart`. The Delivery Note form also uses
  `OrderProgressCard` and `LineProgressBars`, so both stay and look the same there until step 3.
- **Actions** still come from the server (`server_driven_workflow_actions.md`), in
  `controller.deliveryActions`. The card only picks which is primary. It must work for an
  action it has never seen, so rank by the server's order and fields, not by action name.
- **When there is no position on the track:**
  - `orderProgress` is null (any other name prefix): no track, only the status as text.
  - `step` is 0 (a status the app does not know): the status as text, and no stage marked.
  - Cancelled: the status as text, no track. The grey track and the warning are in Details.
  - A returned delivery does have one: To Deliver, in orange, with the reason.
- **Keep:** the matched mark and serial (not in the prototype), case filter (opened from
  Packing), On / Not on Delivery Note filter, totals at the end of the list, Excel export, item
  fields, printing, live-sync state, retry when the actions cannot be read, the "document
  changed" warning, timeline and manual status.
- **Tests:** each status and an unknown one, both kinds of order and a name of neither, a
  Delivery Note that is loading, unread or one of several, a contradiction, no action allowed,
  one and several actions, an unknown action, an action in progress or refused, line order
  equal to the POS Upload's, table figures equal to the bars', and large text, where the table
  and the pinned bar are tightest. Pinned bar: when each stage appears, no jump in the tabs, no
  button without a main action, busy state, and a refusal scrolling back to its notice. The
  existing order progress and packing tests stay, moved to where the information now is.

### Step 3: Delivery Note, Checklist

- **Layout:** pieces left with a progress bar; To pick, Picked and All filters; large rows with
  the quantity left; last scan, scan field and Save docked. Details opens from the header.
- **Files:** `delivery_note/form/delivery_note_form_screen.dart` and its `widgets/`.
  `so_pick_header.dart` already shows pick progress: extend it.
- **Limits:** the app cannot tell which rack holds a batch (`batch_age_validation.md`). A row
  shows no single "go to" rack; the item sheet keeps its item-level rack list.
- **Keep:** notes without a Sales Order (POS Upload or neither), which the prototype omits and
  which need the same layout with voucher lines; strap and buckle warnings; target rack; Work
  Order check; choosing between matching items; voucher assignment; swipe to delete; pull to
  refresh; error banners.
- **Not included:** Submit, and "scan the rack once" from By rack.
- **Tests:** existing pick, line-limit, batch and autosave tests unchanged, plus the new rows
  for order-bound, voucher-bound and free notes.

### Step 4: Stock Entry, Two lanes

- **Layout:** From always left, To always right, in the header, rows and item sheet. A side
  the type does not use stays in place as "New stock" or "Leaves stock".
- **Files:** `stock_entry/form/stock_entry_form_screen.dart`, `widgets/items_tab/`,
  `widgets/item_form_sheet/rack_section.dart`, `widgets/details_tab.dart`.
- **Colour:** cyan for From and purple for To, both in the `AppColors` ramps. Cyan is also an
  accent users can choose as the app colour, so check that lanes stay distinct from buttons
  there. Always show the word and icon: colour is never the only signal.
- **Keep:** POS Upload serial groups, Work Order and BOM view, Manufacture, automatic source
  rack, auto-add timer, live-sync state, entry type search, "Already stored in" racks. Submit
  exists here today and stays, under the same permission check.
- **Rules unchanged:** a rack scan fills source first, then target (`stock_entry_flow.md`).
- **Tests:** every entry type, rack scan order, same rack refused, no stock, narrow screens
  and large text, where two lanes are tightest.

### Step 5: Packing Slip, Case and rest and Checklist (released in 2.95.0)

The screen from before 2.95.0 was added back as a third choice, **Tabs**, on 30 December 2026 at
the user's request (released in 2.96.0). The same day the user had Case and rest and Checklist
joined into one layout, **Combined**, which replaced both.

Both layouts were built with a per-user choice, and with case switching in the same step.
`packing_slip_form.md` describes the form as it is now and is the document to keep up to date. The rest of this
step is the plan they were built from. Share is not on the form: it had no share button before.

- **Layout:** the open case on top, "Still to pack" tiles below, scan field and Save docked.
- **Files:** `packing_slip/form/packing_slip_form_screen.dart`, its `widgets/`, and
  `packing_slip_form_controller.dart`.
- **New logic:** each case is its own Packing Slip document. Previous, next and New case
  therefore load another document in place. `relatedPackingSlips` already lists them. Unsaved
  changes must be saved or discarded first, and scans must wait while the case changes.
- **Addition agreed in the recommendation:** tapping the case title opens a case list, for
  notes with many cases.
- **Tiles:** names are cut short at half width. Use one column when text is large.
- **Packing limits, done in 2.90.1:** `abe2c862` refuses a fully packed row and `bc345357` counts
  what the note's other slips hold, so "Still to pack" is right on notes with several cases.
  Keep its banner for slips that are loading or cannot be read.
- **Keep:** the unlinked-row banner, strap and buckle block, invoice serial choice, POS Qty,
  auto-add timer, total quantity, owner and modified details, share, discard prompt.
- **Could be split:** ship the layout for one case first, then case switching.
- **Tests:** switching with unsaved changes, a scan during a switch, a submitted or cancelled
  neighbour, New case numbering, over-packing refused, and quantities held by other draft and
  submitted slips counted.

### Step 6: Home, Do next

- **Layout:** greeting, open and overdue counts, type chips, then work under Now, Today and
  Later. Attendance, backups and pulse follow. Scan field docked, Create in the header.
- **Files:** `home/home_screen.dart`, `home/home_controller.dart`, `home/widgets/`.
- **New logic:** today Home loads counts, and three drafts of the selected type only. Do next
  needs one merged list across types. Use the existing permission checks and
  `actionableFiltersFor`, a small limit per type, and "See all" to the filtered list.
  Counts stay the server's, so a short list never looks like the full total.
- **Ranking (pure function, unit-tested):** Now = failed backup, overdue tasks, the running job
  card. Today = tasks due today and POS Uploads in progress. Later = other drafts, newest first.
- **Risk:** more requests on every open. Load the list once, show partial results if a type
  fails, and compare load time with today's on a phone.
- **Keep:** Mine and Everyone, viewing another user, attendance cards, rack contents, scan
  sheets, performance timeline.

## 6. Done, for each step

1. `flutter analyze` is clean and the full test suite passes.
2. Widget tests cover loading, empty, error, light, dark and large text.
3. Every "Keep" item above is checked off.
4. Tried on the Pixel 7 beside the Play app, as an ordinary user, with a real scanner for
   steps 3 to 5.
5. The screen's own document and `doctype_form_view_conventions.md` match the new layout.
