# Packing Slip form: layouts and cases

Built on 30 December 2026 from the Frappe Sketch prototype
[multimax-packing-slip](https://sketch.frappe.io/u/asifmohtesham/multimax-packing-slip).
Automated tests and rendered screens only: not tried on a phone or with a scanner yet.

## Layouts

Each user picks one under ⋮ > Change layout on the form, or Account > Packing Slip screen. It
is kept on the phone (`packing_slip_layout::<user>`). Both do the same things.

| Layout | On screen |
|---|---|
| **Case and rest** (default) | Case title with previous, next and New case; what the case holds; "Still to pack" tiles; completed rows, folded |
| **Checklist** | A strip of cases with their quantity; what is left of the note, this case beside the others; Pending / Completed / All; rows by invoice serial, what is left first, each with the cases that hold it |

Tiles go to one column on a narrow screen or with large text. Until a filter is picked, a draft
opens on Pending while something is pending, and on All otherwise.

Shared by both:

- **Header:** toolbar only (`DocTypeFormHeader.compact`), with reload, sync state and ⋮. There
  are no tabs; ⋮ > Details has the customer, case numbers, Delivery Note, PO, owner and dates.
- **Dock:** total quantity of the case, Save, scan field. With the keyboard open only the scan
  field stays. A submitted or cancelled slip has the total alone.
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

## Code map

In `lib/app/modules/packing_slip/form/`:

| File | What |
|---|---|
| `packing_slip_form_screen.dart` | Frame, header, menu, loading and error states |
| `packing_slip_layout.dart` | The choice and its sheet (`global_widgets/layout_choice_sheet.dart`, shared with CRM Lead) |
| `packing_case.dart` | `PackingCase` and `packingCases` |
| `packing_slip_form_controller.dart` | "Cases of the note" and "What is still to pack" |
| `widgets/packing_slip_case_and_rest.dart`, `widgets/packing_slip_checklist.dart` | The two layouts |
| `widgets/packing_slip_dock.dart` | Total, Save and scan field |
| `widgets/packing_slip_row.dart` | What rows and tiles share: tap, swipe, spinner, tint after a scan |
| `widgets/packing_slip_cases_sheet.dart`, `widgets/packing_slip_details_sheet.dart` | Case list and Details |

Tests: `test/widget/packing_slip_layouts_test.dart`, `test/unit/packing_slip_other_slips_test.dart`,
`test/unit/packing_slip_fully_packed_test.dart`; the fake server is
`test/support/packing_slip_form_kit.dart`.

## Still to check on a device

Scanner input in both layouts, a scan while a case is opening, the item sheet's auto-add timer,
and a new case saved against a server, as an ordinary user.
