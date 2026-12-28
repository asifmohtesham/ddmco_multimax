# CRM module

Leads, deals, follow-up tasks and notes for salespeople, on the **Frappe CRM** app installed beside
ERPNext. Its `CRM Lead` and `CRM Deal` are not ERPNext's `Lead` and `Opportunity`; never mix them.

**Status (27 December 2026): in 2.90.0 for Android.** [Before launch](#before-launch) lists what is still open.
Why the scope is what it is: [`crm_module_brief.md`](crm_module_brief.md).

## Screens

The drawer group is "CRM". It is hidden where the site has no Frappe CRM or the user may not read the DocType.

| Screen | Route | What it does |
|---|---|---|
| Leads | `/crm/lead` | Search, stage chips, sort. Converted leads are left out |
| Lead | `/crm/lead/form` | One of [three layouts](#lead-layouts). Change stage, Reassign, Call, WhatsApp, notes, follow-ups, Convert to deal; Open deal once converted |
| Deals | `/crm/deal` | As leads, plus an Open filter (neither won nor lost), value and closing date |
| Deal | `/crm/deal/form` | Tabs Details, Activity, Notes, Tasks, with contacts (read-only), next step, value, probability |
| Follow-up Tasks | `/crm/task` | The user's own open tasks: Overdue, Today, Upcoming, No date. Tick to finish, with Undo |
| Task | `/crm/task/form` | Title, status, priority, due date and time, assignee, description, and the customer it is about |

Not in this release: board view, organisation and contact screens, quotations, reports, lead import,
offline use.

## Lead layouts

Since 2.92.0. Each user picks one under ⋮ > Change layout on a lead, or Account > Lead screen. The choice is kept
on the phone for that user; without one it is the call card. All three can do the same things. They come from the
Sketch prototype [multimax-crm-lead](https://sketch.frappe.io/u/asifmohtesham/multimax-crm-lead) (private).

| Layout | The page | After a call or chat |
|---|---|---|
| Call card | Next follow-up, last note, a big Call button. Activity, Notes, Tasks and Details open one level down | Full screen, one question at a time; choosing the time saves |
| Tabs and dock | Tabs as on a deal, contact buttons at the bottom | One sheet with outcome, follow-up and note |
| One timeline | Follow-ups and history in one list with filters, details folded away | The same questions at the top of the page |

Rules they share:
- `CrmOutcomeDraft` holds and saves what is recorded: call log, then note, then follow-up. What is saved stays saved
  when a later part fails, and Try again sends only the rest.
- An answered call finishes the user's earliest open task that is late or due today; otherwise that task moves to the
  new time. The user can change this with the Finish box. Without such a task, a new one "Call {first name}" is made.
- A new follow-up is for the person who called. If somebody else owns the lead, the form offers to choose.
- When a new follow-up gets no answer from the server, the app reads the tasks again and looks for it before it
  reports a failure, so a second try does not remind twice.
- While a lead is edited, Cancel and Save are at the bottom and the ⋮ menu is hidden.
- Deals keep their tabs and their own outcome sheet.

## Rules

**Who sees what**
- The server decides. The lead and deal lists never filter by owner or team, and the app has no role list.
- A new lead or deal is always sent with its owner. Without one, the person who made it could not see it.
- If a user can no longer read a record they reassigned, its form closes.

**Stages**
- Names, order, colour and type come from the server. Test a stage's `type` (`Won`, `Lost`), never its name.
- A `Lost` stage needs a reason, and the reason "Other" also needs a note.
- The stored reason stays when the record later leaves the lost stage.

**Saving**
- Forms send only the changed fields, with the `modified` value that was read. If someone else saved first,
  the server refuses. The typed text stays, and the user reloads.
- When that happens to a note, the app shows the other person's version, and saving again replaces it.
- Finishing a task sends only its status, without `modified`, so it cannot conflict.
- When a create gets no answer, the message says that it may already be saved. Saving again could make a second one.
- Notes and task descriptions are HTML on the server and plain text in the app. Unchanged text is not sent.
  Changed text loses its Desk formatting, and the app warns first.

**Converting a lead**
- Always the server's `convert_to_deal` with `if_converted: 'Return Existing'`, so repeating it is safe.
  Older versions otherwise make a second deal.
- The server refuses a lost lead. Unsaved changes must be saved first.

**Calls and WhatsApp**
- The phone's own apps open. The app cannot know whether the call was answered, so it asks on return.
- The outcome goes into a `CRM Call Log`. **Every sales user can read every call log**, so the typed text goes
  into a note instead.
- The log keeps one id over retries, so it is not saved twice. Once sent, the outcome is locked.
- A log needs the caller's own number: from ERP, else the one typed once on that phone.
- WhatsApp needs a country code. A local UAE number (`05…`) gets 971; one that is too short disables the button.

**Tasks and reminders**
- A due date needs a time, because Frappe CRM reminds only about tasks with one.
- `all_day` exists only on newer versions. The app respects it but does not offer it.
- Reminders come from the server: Frappe CRM (v16.10.0 or later) creates them, an n8n workflow sends the push, and
  the app opens the task. They use the Android channel `crm`. The workflow and its runbook are in the private
  `erp-scripts` repository, `crm-reminders/` (branch `crm-reminders`, not merged or switched on yet).

## Server calls

All of them are in `CrmProvider`. Lists, reads and saves are ordinary `/api/resource` requests on `CRM Lead`,
`CRM Deal`, `CRM Task`, `FCRM Note`, `CRM Call Log`, `CRM Lead Status`, `CRM Deal Status` and `CRM Lost Reason`.
The user's own number is read from `User`. The methods are:

| Method | Note |
|---|---|
| `crm.api.activities.get_activities` | `[activities, calls, notes, tasks, attachments]`. A deal's answer includes its lead's history |
| `crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal` | Returns the deal's name |
| `crm.fcrm.doctype.crm_deal.crm_deal.create_deal` | Needs a JSON body. Also makes or finds the organisation and contact |
| `crm.api.session.get_users` | `[users, crm_users]`; the app uses the second |

Things that surprise:
- A refused version is 417 `TimestampMismatchError`; a repeated call log id is 409.
- `CRM Task` names are numbers. Naming `all_day` in a field list fails on older versions, so the task list asks for `*`.
- A deal made with only a contact name has no `lead_name`; the name is in `first_name` and `last_name`.
- With forecasting on in Frappe CRM, a deal needs an expected value and closing date. A new deal offers both;
  converting a lead does not ask for them, so the server can refuse.

## Code

Everything is under `lib/app/modules/crm/` unless a path is given.

| Where | What |
|---|---|
| `lib/app/data/providers/crm_provider.dart`, `lib/app/data/models/crm_*.dart` | Requests and models |
| `crm_logic.dart` | Pure rules: stages, task groups, WhatsApp numbers |
| `crm_errors.dart` | What the user is told when a request fails |
| `crm_list_controller.dart`, `crm_list_screen.dart` | Shared by the lead and deal lists |
| `crm_edit_controller.dart` | Loading, unsaved text, saving, conflicts; shared by all three forms |
| `crm_record_form_controller.dart` | Adds stage, owner, history, contact; leads and deals |
| `crm_record_form_screen.dart` | The deal form |
| `lead/form/crm_lead_layout.dart` | The layouts, the saved choice and its picker |
| `lead/form/crm_lead_call_card.dart`, `crm_lead_tabs.dart`, `crm_lead_history_list.dart` | The three layouts; `crm_lead_parts.dart` holds what they share |
| `crm_outcome_draft.dart`, `widgets/crm_outcome_form.dart` | What is recorded after a call or chat, and its forms |
| `widgets/crm_follow_up.dart`, `widgets/crm_when_picker.dart` | Next follow-up card, setting and moving it |
| `crm_timeline_controller.dart` | Activity, Notes and Tasks of one record, from one request |
| `crm_contact_launcher.dart` | Calls, WhatsApp and their outcome |
| `crm_open.dart` | Opening one CRM form over another |
| `lead/`, `deal/`, `task/` | What differs per DocType |

When changing it:
- **At most one form of each kind can be open**, because GetX shares a controller by type. Call `closeCrmForm`
  (or `openCrmRecord`) before opening one, or the second shows the first one's record.
- To add a field, add a `CrmField` to the form controller's `fields`. Reading, saving and unsaved-text
  handling follow from it.
- Sheets that hold typed text set `enableDrag: false` and ask in a `PopScope` before closing.
- `Get.bottomSheet` already lifts a sheet above the keyboard. Adding `viewInsets` again hides the field being typed in.
- Tests use `test/support/crm_test_kit.dart`, a fake server that records every request:
  `flutter test test/unit/crm_*.dart test/widget/crm_*.dart` (in Bash; PowerShell does not expand `*`). When one widget test fails, those after it can
  fail too; rerun it alone with `--plain-name`.

## What was tested

- **Server calls:** erp-testing, CRM v16.3.0, as ordinary sales users and a manager. Results are in the
  [brief](crm_module_brief.md#checked-on-erp-testing-2026-12-25-crm-v1630-frappe-16602).
- **App:** on a Pixel 7 against erp-testing, as an ordinary sales user: the whole module in light and dark mode, then
  customer names on tasks and the review fixes in light mode. The locked call outcome and the refusal of a record
  that already exists have automated tests only.
- **CRM v16.10.0, 2026-12-27, erp-testing:** all 67 server checks as two salespeople and a manager: another
  salesperson's leads, deals, tasks and notes can't be listed, opened, changed or deleted, and the server's own
  schedule creates one reminder per due task. On the Pixel 7 in light mode: lead list, new lead, edit, stage, lost
  reason, note, task, convert, deal list, task list.
- **Reminder pushes, 2026-12-27:** real pushes from a temporary n8n workflow on erp-testing to the Pixel 7, with the
  app open, in the background and closed. Tapping each opened its task.
- **Lead layouts, 2026-12-29:** automated tests of each layout and rendered screens in light and dark mode. Not tried
  on a phone or against a server.
- **Not tested:** iPhone, v15, and CRM records on the live site.

## Before launch

1. Done 2026-12-27: Frappe CRM v16.10.0 on live and erp-testing (`erp-scripts` `crm-upgrade/PLAN.md`). A site on an
   older version lets every sales user read, change and delete every task and note, and creates no reminders.
2. Done 2026-12-27: the server check was repeated on v16.10.0. Call logs, and tasks and notes attached to one, stay
   readable by every sales user.
3. ~~Fill in Frappe CRM's Sales Hierarchy and switch it on.~~ Done 2026-12-27 (`erp-scripts` `crm-sales-teams/`). A new Sales Manager sees
   everything until they get a row there.
4. Merge the reminder workflow, import it into n8n and switch it on, following its README.
5. Test on an iPhone, including a reminder with the app open, in the background and closed. Android: done 2026-12-27.
6. Android: 2.90.0+203, Play closed testing, 2026-12-27. iPhone: after step 5.

Open decisions:
- A former owner keeps access to a reassigned lead, because Frappe CRM leaves them assigned. Is that wanted?
- May every sales user see who was called? That is how `CRM Call Log` works.
