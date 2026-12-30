# Packing Slip form: layouts and cases

Built on 30 December 2026 from the Frappe Sketch prototype
[multimax-packing-slip](https://sketch.frappe.io/u/asifmohtesham/multimax-packing-slip).
Tried on a Pixel 7 against erp-testing the same day (see the end). Not tried with a real scanner.

## Layouts

Each user picks one under ⋮ > Change layout on the form, or Account > Packing Slip screen. It
is kept on the phone (`packing_slip_layout::<user>`). All do the same things.

| Layout | On screen |
|---|---|
| **Case and rest** (default) | Case title with previous, next, New case and what is left of the note; what the case holds: rows packed since it was opened first, the last one on top, then the others by invoice serial (`rowsLastPackedFirst`; the slip itself stays sorted by serial); "Still to pack" and, folded, "Completed", as rows under their invoice serial |
| **Checklist** | A strip of cases with their quantity; what is left of the note, this case beside the others; Pending / This case / Completed / All, which count and list Delivery Note rows; rows by invoice serial, each with the cases that hold it |
| **Tabs** | The form as it was before 2.95.0: Details and Items in tabs, Save in the header, All / Pending / Completed, a card per invoice serial that opens (one at a time), Total Qty and scan field below |

After a scan Case and rest scrolls to the row that was packed; after a tap the list stays where it
is. Until a filter is picked, a draft
opens on Pending while something is pending, and on All otherwise. Tabs always starts on All, as
it did.

Tabs uses the same controller, so everything under "Cases" holds for it too: ⋮ > All cases opens
another case or starts a new one. On a phone on its side the filters scroll with the list and the
dock of the other layouts takes the place of the two bars.

Shared by Case and rest and Checklist:

- **Header:** toolbar only (`DocTypeFormHeader.compact`), with reload, sync state and ⋮. There
  are no tabs; ⋮ > Details has the customer, case numbers, Delivery Note, PO, owner and dates.
- **Dock:** total quantity of the case, Save, scan field. With the keyboard open only the scan
  field stays. A submitted or cancelled slip has the total alone. On a phone on its side it is
  one row.
- **Side bars:** on a phone on its side everything stays clear of the camera and navigation bar
  (`sideInsets`), and the strip keeps the open case in view when the phone is turned.
- **Rows:** tap to pack or to change what the case holds, swipe to remove.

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

## Why Case and rest is the default

The three were compared on 30 December 2026 at the size of the Zebra TC15 (360 x 800), with packing
figures from erp-testing (median 3 rows a case; 90% of cases are on notes with several). Case and
rest won narrowly: only it showed what is in the carton at once. The faults found were fixed the
same day: full cases hid what is left and the row just packed, the two-column tiles cut names and
batches, and the checklist could not show one case. Nobody has watched a packer yet. If they
mostly tap instead of scan, or often ask what is left, the checklist may be the better default.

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
| `packing_slip_form_screen.dart` | Frame of the first two layouts, loading and error states |
| `packing_slip_layout.dart` | The choice and its sheet (`global_widgets/layout_choice_sheet.dart`, shared with CRM Lead) |
| `packing_case.dart` | `PackingCase` and `packingCases` |
| `packing_slip_form_controller.dart` | "Cases of the note" and "What is still to pack" |
| `widgets/packing_slip_case_and_rest.dart`, `widgets/packing_slip_checklist.dart` | Case and rest, Checklist |
| `widgets/packing_slip_tabs.dart`, `widgets/packing_slip_total_qty_bar.dart` | Tabs |
| `widgets/packing_slip_more_menu.dart`, `widgets/packing_slip_note_state.dart` | ⋮ menu; what shows while the Delivery Note is not there |
| `widgets/packing_slip_dock.dart` | Total, Save and scan field |
| `widgets/packing_slip_row.dart` | What rows share: tap, swipe, spinner, tint after a scan; `PackingSerialCard`, the rows of one invoice serial |
| `widgets/packing_slip_cases_sheet.dart`, `widgets/packing_slip_details_sheet.dart` | Case list and Details |

Tests: `test/widget/packing_slip_layouts_test.dart`, `test/unit/packing_slip_other_slips_test.dart`,
`test/unit/packing_slip_fully_packed_test.dart`; the fake server is
`test/support/packing_slip_form_kit.dart`.

## Checked on a device

Pixel 7, erp-testing, 30 December 2026, scans sent as key presses: both layouts in light and
dark, next, previous and the case list, a scan while a case is opening (it lands in the new
case), a scan of a row that is fully packed, new cases, leaving a case right after an item was
added (it is saved first), a changed quantity, the keyboard, and landscape.

Tabs, the same day: light and dark, cards, a row and a scan up to the item sheet (nothing was
saved from it), a full row refused, All cases, and landscape.

"Auto-submit valid items" (Session Defaults) does nothing on this form: `setupAutoSubmit` waits
for a successful save, not for a valid sheet. It was so before the layouts.

Still to check: a real scanner, an ordinary user (the account used has wide rights), iPhone.
