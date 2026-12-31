# Fields sheet of a card

Chosen by the user on 31 December 2026: **Outline**, from the Frappe Sketch prototype
[multimax-fields-sheet](https://sketch.frappe.io/u/asifmohtesham/multimax-fields-sheet).
POS Upload (items) and Packing Slip (Combined) use it. Reports without a layout keep the plain
list of ticks.

## What it does

- The list has the shape of the card: a field inside another one is indented under it.
- Tick: show or hide, also for a field inside another one. A lock means always shown.
- Drag the handle up or down to reorder, sideways (24 px) to put a field inside the one above or take it out.
  Saved when let go; an interrupted drag changes nothing. The handles keep clear of the edge where a
  swipe is Android's Back (`systemGestureInsets`); without that, taking a field out closed the sheet.
- Tap a name: Show, Label, Text (Normal / Muted / Bold), Place, Fields inside (Below / Beside), Width
  (only where the card has columns), Order. Everything a drag does can be done here too.
- Show labels: all off, or back to those the card starts with. Reset: everything as it starts.
- The example over the list is made up and has every field filled in, so each change can be seen.

## Rules

- A field is in one place. A layout saved earlier, where it could be nested twice or nested and on
  its own, keeps the first cell it is nested in.
- Two levels only. A field with fields inside, a locked field and an image cannot be nested; nothing goes in an image.
- Hiding a field hides what is inside it.
- "Show when" is no longer offered. One that was saved still works; its field's settings say so and can remove it.

## Storage

Two entries per site and user, as before, so older layouts are read as they are:
`<id>` has the ticks of fields on their own, `<id>_layout` the order, columns and cells. New in a cell:
`label` and `style` of the field itself, and `shown: false` on a hidden nested field; each only when it is not the default.

## Code

In `lib/app/modules/global_widgets/report_fields/`: `fields_outline.dart` (`FieldsOutline`, the tree and
every change to it, no widgets), `report_fields_outline_sheet.dart` (the sheet), `report_fields_layout.dart`
(saving). To use it on another card: a `ReportFieldsDefinition` (`labelled`, `style`, `image`, `locked`),
a default `FieldsLayout`, a card drawn from a `FieldsOutline`, and `ReportFieldsAction` with `layout` and `preview`.

Tests: `test/unit/fields_outline_test.dart`, `test/unit/report_fields_layout_test.dart`,
`test/widget/pos_upload_item_fields_test.dart`, `test/widget/packing_slip_layouts_test.dart`.

Tried on the Pixel 7 on 1 January 2027 (erp-testing): dragging in every direction, holding a field at
the bottom edge (the list scrolls from 24 px above the navigation bar), hiding, labels, columns, Reset
and Back, light and dark. Not tried: an iPhone, three-button navigation, a draft slip being packed.
Known: when the phone changes between light and dark while the sheet is open, its top and bottom edge
keep the old colour until it is opened again.
