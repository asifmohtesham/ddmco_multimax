# POS Upload form: Stage track

Layout chosen on 29 December 2026 (`screen_redesign_plan.md`, step 2). No server call, rule or
permission changed with it; actions still come from the server
(`server_driven_workflow_actions.md`), figures from `PackingOverview` and `OrderProgress`
(`packing_slip_overviews_analysis.md`, 7.1 and 7.5).

## What is on the screen

1. **Track:** status, "Step 4 of 7", the stages, customer and customer note. Below 600 px of
   screen width the stages stand under each other (`OrderSteps`): a mark on a line, the stage and
   its state or time; a document under way also has its bar and figures. From 600 px (a tablet, or a
   phone on its side) they stand next to each other (`OrderStepper`): marks on a line, under each the
   stage and the same state, time and figures; the line after a document under way is its bar. A
   name is never cut or broken inside a word: with large text the stages go on in a second row.
   The line that stays under the header while scrolling is horizontal everywhere. A status
   without a place on the track (Cancelled, or one this app does not know) stands alone as text.
2. **Notices:** a refused action (red, can be dismissed), "Returned: ..." while the order is To
   Deliver again, a contradiction between status and Delivery Note, and a Delivery Note that is
   ambiguous or cannot be read.
3. **Next step card** (titled "Status" once Completed or Cancelled; from To Deliver on, its title is the status
   itself, word for word) with every action the server
   offers. "Try again" when they could not be loaded, "Open Delivery Note" while it is being
   prepared, "Change status" (opens Details) on a site without the workflow.
   While the Delivery Note or its slips are loading or cannot be read the card says so and
   names no next step.
4. **Tabs:** Items, Packing (only for orders that a Delivery Note delivers), Details. A sideways
   swipe changes tab.
   - **Items:** DN, Draft and Packed per line, in the order of the POS Upload; Qty alone without
     a Delivery Note. Problems are named under the item. A tap opens a line: its two bars, cases,
     the fields picked in Fields (`fields_sheet.md`), serial and slip rows. The list ends with the totals.
   - **Packing:** the Delivery Note, the Packing card, the cases. A tap on a case lists its lines.
   - **Details:** Stock Entry (MX-/KX- orders), Order Progress card (from 600 px with the same named
     stages as the track), fields, manual status, timeline.

On a phone on its side the navigation bar and the camera cover the sides. All content, the header's
title and actions included, stays clear of them (`sideInsets`, and `avoidSideInsets` of
`DocTypeFormHeader`, which the Delivery Note form uses too and other forms leave off); the colours fill the full width.

With large text or a narrow screen the figures go under the item name, each with its label.

## The main action

`primaryDeliveryAction` takes the first action in the server's order whose icon goes forward
(`forward`, `local_shipping`, `storefront`, `done`, `task_alt`). It never looks at the name. An
action with another icon, or none, is shown in the card like the others but is never the main
one. To make a new action the main one, give its transition one of those icons in Desk.

## While scrolling

| What has scrolled away | Under the header |
|---|---|
| nothing | nothing |
| the track | the track on one line, 36 px |
| the card too | status, short track and the main action, 56 px |

- From 600 px the parts of this track have the stage names under them when all fit on one line and in
  the height above (`OrderTrack.named`), as on a phone on its side. Otherwise, such as beside the
  button on a small tablet or with large text, it has the bars alone.
- The tabs pin below the 56 px bar, at the same moment the card is gone, so nothing jumps.
- The bar has no button when there is no main action.
- A refusal scrolls back to its notice at the top.
- A tab opens under the pinned bar. A short tab or a search keeps the page where it is.

`PinnedOverlaySliver` (`global_widgets/pinned_overlay_sliver.dart`) holds the bar: it takes no
room itself but the pinned slivers after it stop below it. `HeightReporter` gives the heights of
the track and the card, since both depend on the text.

While actions are read again the old ones stay, disabled, so the page keeps its height.

## Code

All in `lib/app/modules/pos_upload/form/`:

| File | Holds |
|---|---|
| `pos_upload_form_screen.dart` | Header, scrolling, tabs |
| `pos_upload_next_step.dart` | Main action and the wording of the card |
| `widgets/pos_upload_stage_track.dart` | Track, notices, card, pinned bar |
| `widgets/pos_upload_action_button.dart` | An action's button; the one main button |
| `widgets/pos_upload_items_tab.dart` | Search, chips, table |
| `widgets/pos_upload_line_detail.dart` | An opened line |
| `widgets/pos_upload_packing_tab.dart`, `..._linked_document.dart` | Packing tab |
| `widgets/pos_upload_details_tab.dart` | Details tab |

Tests: `test/widget/pos_upload_stage_track_test.dart`, `pos_upload_landscape_test.dart`, `packing_forms_test.dart` and the other
`pos_upload_*_test.dart` files.

## Checked on a phone

Pixel 7, 29 December 2026, debug build on the testing server, read only: orders that were Pending,
In Progress (Delivery Note and Stock Entry), To Deliver, Delivered and Completed; an opened line,
cases, search, scrolling, sideways swipe, dark mode, and an action's dialog opened and closed.

Actions, same day, same phone and server (test orders, debug build with the vertical steps of
2.94.0), each checked on the server afterwards: Cancel with a typed reason, Reopen, Out for
Delivery (a fast double tap recorded it once), Delivered from the pinned bar with the driver
already filled in, Undo Delivered, Undo Dispatch and Revert to Pending. Out for Delivery on an
order without a submitted Delivery Note was refused: the reason showed in the red notice and the
order did not change. Out for Delivery and Cancelled orders were seen on the way.

Not checked on a phone: Pick up, Delivery Return, Complete, an ordinary user (the tester is a
Stock Manager), large text, an iPhone. Widget tests cover actions, refusals and large text.

The named stages next to each other and the side insets (30 December 2026) were checked in widget
tests and rendered images only, not on a phone.
