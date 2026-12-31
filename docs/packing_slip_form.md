# Packing Slip form: layouts and cases

Built on 30 December 2026 from the Frappe Sketch prototype
[multimax-packing-slip](https://sketch.frappe.io/u/asifmohtesham/multimax-packing-slip).
Tried on a Pixel 7 against erp-testing the same day (see the end). Not tried with a real scanner.

## Layouts

Each user picks one under ⋮ > Change layout on the form, or Account > Packing Slip screen. It
is kept on the phone (`packing_slip_layout::<user>`). Both do the same things.

| Layout | On screen |
|---|---|
| **Combined** (default) | A strip of cases with their quantity, All cases before it and New case after it; every item the open case holds, by invoice serial (`caseBySerial`): the serial packed last on top with all the case holds of it, its last packed row first, then the others by number (the slip itself stays sorted by serial); see "Nested fields" and "Two sections" below; Pending / Completed / All, which count and list Delivery Note rows; those rows by invoice serial, each with the cases that hold it |
| **Tabs** | The form as it was before 2.95.0: Details and Items in tabs, Save in the header, All / Pending / Completed, a card per invoice serial that opens (one at a time), Total Qty and scan field below |

Two sections, so that a figure of the open case is never read as one of the whole note:

- **The case**: "Case 3" and its total, over the items it holds. An empty case says so instead.
- **Delivery Note**: "1032 left", a bar of what is packed, "1032 of 2064 packed in 6 cases", then
  the filters and the note's rows, as wide as the screen like the rows of the case (asked for by the
  user, 31 December 2026), so all text starts under the headings. `filledCases` counts cases that hold something of the note, a
  slip for cases 3 to 6 as four; the count is left out while the other slips are not known. A row packed
  over its quantity counts as full, not more.

### Nested fields

Chosen by the user on 31 December 2026 from the prototype
[multimax-packing-slip-field-names](https://sketch.frappe.io/u/asifmohtesham/multimax-packing-slip-field-names?v=field-names.nested-fields).
Each field sits inside the one it belongs to, in the case and in the Delivery Note:

- **Heading:** the POS Upload Item's Item Name inside its row number, which is the Invoice Serial
  Number: `1. Card Holder 6 Slot`, full stop and space (`PackingSerialHeading`). Without that line
  the name is that of the first Delivery Note row of the serial, else of the item (`nameOfSerial`).
  Rows without a serial are under "No invoice serial".
- **Inside, behind a line:** Item Image, Item Code, Variant Of, Batch No and Qty, with the UOM in the
  Qty (`40 Nos`). The server leaves the UOM out of a slip's rows, so it comes from the Delivery Note
  row (`uomOf`). In the Delivery Note also Row # and the cases that hold the row.
- **Item Name** is on an item only when it says something else than the heading (capitals and
  spaces do not count). A POS Upload line is often delivered as several Items, so this is common.
- **Item Group** is on each item. Until the Fields sheet it was in the heading when all items of a
  serial shared it.

**Fields** (header icon, Combined only) arranges all of this; see `fields_sheet.md`. It replaced ⋮ >
Hide / Show field labels. A user who had hidden the labels (`packing_slip_field_labels::<user>`, only
read now) starts with them hidden. The fields and their places are in `packing_slip_fields.dart`:

- Invoice Serial Number, Item Code and Qty always show (the user's decision, 31 December 2026). They and
  Item Image have a set place on the row, so they have no drag handle; other fields go inside them,
  or on their own under the Item Code.
- The Delivery Note rows follow the same choices, without image, Variant Of and Item Group. Row #, the
  quantity left and the POS / DN / PS Qty in the headings are not fields and stay.
- Item Name (Item) is left out when it says the same as Item Name (POS Upload), but only while that one shows.
- An only item has its quantity in the case's total alone, unless the user put more than the UOM inside Qty.

A screen reader hears the names of the fields with or without labels.

With text above 115% quantities go below the codes, so that codes are not broken.

Until 31 December 2026 one line held both ("Case 3: 180 · 1032 of 2064 left"), over a bar that
showed what was packed.

Combined replaced two layouts of 2.95.0, **Case and rest** and **Checklist**, on 30 December 2026.
A phone that still has one of them saved opens Combined.

In Combined a scan scrolls to the row that was packed. After a tap the list stays where it is, also
when the row goes into the case out of sight above it (`_SteadySliver`). Another case starts at
its top; one that does not open leaves the list alone. Until a filter is picked, a draft opens on Pending while something is pending,
and on All otherwise. Tabs always starts on All, as it did.

Tabs uses the same controller, so everything under "Cases" holds for it too: ⋮ > All cases opens
another case or starts a new one. On a phone on its side the filters scroll with the list and the
dock of Combined takes the place of the two bars.

Combined:

- **Header:** toolbar only (`DocTypeFormHeader.compact`), with reload, sync state and ⋮. There
  are no tabs; ⋮ > Details has the customer, case numbers, Delivery Note, PO, owner and dates.
- **Dock:** total quantity of the case, Save, scan field. With the keyboard open only the scan
  field stays. A submitted or cancelled slip has the total alone. On a phone on its side it is
  one row.
- **Side bars:** on a phone on its side everything stays clear of the camera and navigation bar
  (`sideInsets`), and the strip keeps the open case in view when the phone is turned.
- **Rows:** tap to pack or to change what the case holds, swipe to remove.
- **What the case holds** shows Variant Of and Item Group (required by the user, 30 December 2026). Variant Of is a field of the slip's row
  (`custom_variant_of`); Item Group is not, so it comes from the Delivery Note row by `dn_detail`
  and is missing when the note cannot be read or no longer has the row.
- **Item Image** leads each row of what the case holds, in place of the quantity (asked for by the
  user, 31 December 2026). It is the image the Item has now (`getItemImages`), else the one stored on
  the Delivery Note row, else the item's initials. A tap on an image shows it large; a tap anywhere
  else changes the quantity. The quantity of a row is on its right, and only when the case holds
  several items: an only item has the same quantity as the heading.

There is no Submit in the app (`screen_redesign_plan.md`, question 2).

## Cases

Each case is a Packing Slip of its own. `PackingSlipFormController.cases` lists the note's slips
from the rows `PackingSlipLoader` already reads, with the open slip as the form holds it.
Cancelled slips are left out, unless one is open.

`openCase` and `newCase` load another slip into the same form. The Delivery Note, the POS Upload
and the other slips' rows stay, so nothing flashes.

- **Unsaved changes** are saved first. When that fails the user is asked whether to leave
  without saving. An empty new case has nothing to lose and is left without a question.
- **A scan during a switch** waits, then goes into the case that was opened. If the switch
  fails the scan is dropped, never packed into the case the user meant to leave.
- **A case that does not open** leaves the old one as it was.
- **A new case** takes the highest `to_case_no` of the note's slips + 1, read again at that
  moment. It is created on the server with its first item. It is not offered while the open
  case is empty, when nothing is left to pack, or without create permission.
- **Two people** can still take the same number between that read and the first save. ERPNext
  (v15 and v16, `validate_case_nos`) refuses a number only when a submitted slip of the note has
  it, so two drafts may share one until the first is submitted.
- **Slips that may not be read:** only the open case is listed and New case is off; the banner
  says why.
- Autosave is held back during a switch, the realtime connection moves to the new slip, and a
  late answer for the case that was left is not applied to the open one.

## How Combined came about

Case and rest, Checklist and Tabs were compared on 30 December 2026 at the size of the Zebra TC15
(360 x 800). Case and rest showed what is in the carton at once; Checklist showed the cases and
the whole note. After trying both on a phone the user chose parts of each the same day:

- from Checklist the strip of cases, the filters and the rows; from Case and rest what the case
  holds, always in full;
- no "Still to pack" list and no "Other cases" quantity, so the bar has one colour for all that
  is packed;
- no "This case" filter: its rows are on top.

A full case pushes the list below it down. Most cases are short (median 3 rows on erp-testing).
Nobody has watched a packer use it yet.

## Scans and saves

- **A scan while a sheet is open** is refused with a red message at the top of the screen
  (`AppNotification.overSheet`; a snackbar would be behind the sheet) and a vibration. The second
  code of the same label (item and batch read by one pull of the trigger) says nothing.
- **After an item is added or changed** the message names quantity, item and case.
- **Rows packed while a save is running** are kept when it answers and saved right after
  (`_takeSaved`). Such a row has no name yet, so it is found by its Delivery Note row (`_isRow`).
- **The form's own save** comes back as a realtime update and is not reloaded
  (`skipRemoteUpdate` knows the `modified` of each save). A reload whose answer is older than what the form
  holds is dropped.
- **A form below another screen** ignores the scanner.

## Code map

In `lib/app/modules/packing_slip/form/`:

| File | What |
|---|---|
| `packing_slip_form_screen.dart` | Frame of Combined, loading and error states |
| `packing_slip_layout.dart` | The choice and its sheet (`global_widgets/layout_choice_sheet.dart`, shared with CRM Lead) |
| `packing_slip_fields.dart` | The fields of a row, where they start, and the example in the Fields sheet |
| `packing_case.dart` | `PackingCase` and `packingCases` |
| `packing_slip_form_controller.dart` | "Cases of the note" and "What is still to pack" |
| `widgets/packing_slip_combined.dart`, `widgets/packing_slip_case_strip.dart` | Combined, and its strip of cases |
| `widgets/packing_slip_nested.dart` | Heading of an invoice serial, fields with or without their label, the line behind which they are nested |
| `widgets/packing_slip_tabs.dart`, `widgets/packing_slip_total_qty_bar.dart` | Tabs |
| `widgets/packing_slip_more_menu.dart`, `widgets/packing_slip_note_state.dart` | ⋮ menu; what shows while the Delivery Note is not there |
| `widgets/packing_slip_dock.dart` | Total, Save and scan field |
| `widgets/packing_slip_row.dart` | What rows share: tap, swipe, spinner, tint after a scan; `PackingSerialSection`, the rows of one invoice serial |
| `widgets/packing_slip_cases_sheet.dart`, `widgets/packing_slip_details_sheet.dart` | Case list and Details |

Tests: `test/widget/packing_slip_layouts_test.dart`, `test/unit/packing_slip_other_slips_test.dart`,
`test/unit/packing_slip_fully_packed_test.dart`; the fake server is
`test/support/packing_slip_form_kit.dart`.

## Checked on a device

Pixel 7, erp-testing, 30 December 2026, scans sent as key presses: Case and rest and Checklist in light and
dark, next, previous and the case list, a scan while a case is opening (it lands in the new
case), a scan of a row that is fully packed, new cases, leaving a case right after an item was
added (it is saved first), a changed quantity, the keyboard, and landscape.

Tabs, the same day: light and dark, cards, a row and a scan up to the item sheet (nothing was
saved from it), a full row refused, All cases, and landscape.

"Auto-submit valid items" (Session Defaults) does nothing on this form: `setupAutoSubmit` waits
for a successful save, not for a valid sheet. It was so before the layouts.

Combined, Pixel 7 against erp-testing, 30 December 2026 (evening): a saved Checklist opens Combined;
switching cases, All cases, filters, dark mode, landscape, Tabs and back; a new case, adding by tap
and by typed scan, a scan refused while the sheet is open, change, remove, one item split over two
cases; the list stays still while adding below. Quantities matched the ERP; the test slips were
deleted. Found and fixed: the open case was cut off at the left of the strip after switching.

Variant Of and Item Group on the case rows, Pixel 7, 31 December 2026: two cases of a real note in light
and dark, and an item just added by typed scan.

Two sections, Pixel 7, 31 December 2026: a note with six cases in light, dark and landscape, switching
cases, the filters, an empty new case, and its first item by typed scan. Found and fixed: a case
opened from the list was cut off in the strip once the other cases were read.

Item Image on the case rows, Galaxy XCover7, 31 December 2026: a draft case of one item, one of two
items without images, a submitted case of five, the image shown large, the row tap, dark and light.
Found and fixed: the quantities of a submitted case did not end under its total.

Nested fields: Pixel 7, erp-testing, 31 December 2026, submitted slips only: light and dark, labels hidden and
shown, the choice kept after a restart, landscape, changing case after scrolling down. Found and fixed: the case
rows had no UOM. Not tried there: a draft, a scan, large text (rendered in tests only).

Still to check: a real scanner, an ordinary user (the account used has wide rights), iPhone.
