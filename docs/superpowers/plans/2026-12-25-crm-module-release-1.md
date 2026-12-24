# CRM Module Release 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Salespeople work their Frappe CRM leads, deals, tasks and notes in the Multimax app, and get a push before a follow-up is due.

**Architecture:** A `crm` module in the existing GetX structure: three lists, three forms, one provider. The server decides stages, visibility and reminders. Frappe CRM (v16.10.0+) creates the reminder; an n8n workflow turns it into an FCM push.

**Tech Stack:** Flutter, GetX, Dio, `url_launcher`, `firebase_messaging` (all already in `pubspec.yaml`), n8n.

**Spec:** [`docs/crm_module_brief.md`](../../crm_module_brief.md)

## Global Constraints

- Server calls work on v15 and v16. Never branch on the version; tolerate missing fields.
- No custom fields, Server Scripts, ERP Webhooks or DocTypes. Frappe CRM settings and data only.
- The app never filters by owner or team. The server decides who sees what, and who gets a push.
- Read `docs/doctype_list_view_conventions.md`, `docs/doctype_form_view_conventions.md` and the contrast and async rules in `CLAUDE.md` before any screen. No new package.
- Online only. A failed save keeps everything typed.
- `CRM Lead` / `CRM Deal` are not ERPNext's `Lead` / `Opportunity`. Never call those.
- Start by merging `origin/release/play-store`; this branch is behind it. Fetch again before the version bump.
- Tests: run the named file per task. Run the whole suite once, in one process (`flutter test`); parallel shards give false failures in this repo.
- Commit after each green task. End messages with the attribution line in force for the session.

## Screens

| Screen | Route | Content |
|---|---|---|
| Lead list | `/crm/lead` | Name, organisation, stage, mobile, owner. Converted leads hidden. Stage chips, search, sort, New |
| Lead form | `/crm/lead/form` | Tabs Details, Activity, Tasks, Notes. Call, WhatsApp, Change stage, Convert to deal, Reassign |
| Deal list | `/crm/deal` | Organisation, stage, value, expected closing, owner. Quick filter Open. Stage chips, search, New |
| Deal form | `/crm/deal/form` | Same tabs, plus contacts (read-only), next step, value, closing date |
| Task list | `/crm/task` | My open tasks grouped Overdue, Today, Upcoming, No date. Tick to finish |
| Task form | `/crm/task/form` | Title, due date and time, priority, assignee, description, link to its lead or deal |
| Sheets | none | Change stage, note editor, call outcome |

Not in this release: Kanban board, organisation and contact screens, email, quotations, reports, lead import.

## Server calls

| Purpose | Call |
|---|---|
| Lists, read, create, edit, delete | `/api/resource/<DocType>` through `ApiProvider.getDocumentList`, `getDocument`, `createDocument`, `updateDocument`, `deleteDocument` |
| Stages | Lists of `CRM Lead Status` (`lead_status`) and `CRM Deal Status` (`deal_status`) with `color`, `type`, `position`, ordered by `position asc` |
| Lost reasons | List of `CRM Lost Reason` |
| Timeline, tasks and notes of a record | GET `crm.api.activities.get_activities` `{name}`; returns `[activities, calls, notes, tasks, attachments]` |
| Convert | POST `crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal` `{lead, if_converted: 'Return Existing'}`; returns the deal name |
| New deal | POST `crm.fcrm.doctype.crm_deal.crm_deal.create_deal` `{doc: {…}}`, **JSON body** (`doc` is typed `dict`) |
| People to assign | GET `crm.api.session.get_users`; returns `[users, crm_users]`, use the second |
| Log a call | Create `CRM Call Log` |

### Server behaviour that shapes the app

Read in the Frappe CRM source at v16.10.0, compared with v16.3.0 and v15.1.3. Not yet run against a Multimax site.

1. A Sales User sees only leads they own or are assigned. A lead created without `lead_owner` disappears from its creator, so always send it. Same for `deal_owner`.
2. Older versions default `if_converted` to `Create`: a double tap makes two deals. `Return Existing` makes a retry safe.
3. Conversion reuses a contact with the same email or number and copies that contact's name and number onto the lead.
4. A stage whose `type` is `Lost` needs `lost_reason`; the reason `Other` also needs `lost_notes`. Test the `type`, never the stage name.
5. With forecasting on, a deal needs `expected_deal_value` and `expected_closure_date`. The app cannot count on reading that setting, so it always shows both fields and surfaces the server's message.
6. `CRM Task.name` is an integer; everything else uses strings.
7. A reminder fires only for a task with an assignee, a future due **time**, an open status and a lead or deal behind it. It is created 0–15 minutes before, by a five-minute job. All-day tasks get none. v15.1.3 and v16.3.0 have no reminder job.
8. `all_day` exists only in newer versions. The app shows such tasks by date, but does not offer the option.
9. Assigning a lead, deal or task also creates an open `ToDo`. Finishing a CRM task was not seen to close it.
10. `CRM Lead` belongs to the module `FCRM`, and the drawer groups by server module, so the group would be titled "FCRM".
11. Every sales user can read every `CRM Call Log`. Put nothing private in it.

## Review Focus

1. The connection drops after Convert reached the server: a second tap opens the same deal. (Task 6)
2. The user reassigns a lead and loses access to it: the form closes to the list with a message, no error page. (Task 5)
3. A colleague changed the record meanwhile: the save is refused and the typed text stays. (Task 5)
4. A lead without a mobile number, or with a local `05…` number: Call and WhatsApp are disabled, or open the right number. (Task 9)
5. A reminder is tapped while signed out, or for a task since deleted: sign-in first, then the task or a clear message. (Task 10)

## File structure

```
lib/app/data/models/crm_lead.dart, crm_deal.dart, crm_task.dart, crm_note.dart, crm_status.dart, crm_activity.dart
lib/app/data/providers/crm_provider.dart        every CRM request
lib/app/modules/crm/crm_logic.dart              pure rules: payloads, task grouping, phone numbers
lib/app/modules/crm/crm_contact_launcher.dart   call and WhatsApp, then offer to log
lib/app/modules/crm/{lead,deal,task}/           binding, controller, screen, form/
lib/app/modules/crm/widgets/                    stage sheet, activity / tasks / notes tabs, note sheet, call sheet
```

---

### Task 1: Models and pure rules

**Files:** Create the six models and `crm_logic.dart`. Test: `test/unit/crm_models_test.dart`, `test/unit/crm_logic_test.dart`.

**Interfaces — Produces:**
- `CrmLead.fromJson(Map<String, dynamic>)`, `CrmDeal.fromJson`, `CrmNote.fromJson`, with fields named after the server's in camelCase. `CrmDeal.contacts` is `List<CrmDealContact>`.
- `CrmTask.fromJson`: `String name`, `DateTime? dueDate`, `bool allDay`, `bool get isClosed` (`Done`, `Canceled`).
- `CrmStatus {String name, String color, String type, int position; bool get isLost, isClosed}`; closed means `Won` or `Lost`.
- `CrmTimeline.fromMessage(dynamic)`: `List<CrmActivity> activities`, `List<CrmNote> notes`, `List<CrmTask> tasks`. `CrmActivity {String kind, DateTime? at, String owner, String text}`.
- `Map<String, dynamic> newLeadPayload({required String owner, required Map<String, dynamic> values})`
- `Map<String, dynamic> stagePayload(CrmStatus s, {String? lostReason, String? lostNotes, String? modified})`
- `String? stageError(CrmStatus s, {String? lostReason, String? lostNotes})`
- `enum TaskBucket { overdue, today, upcoming, noDate }`, `TaskBucket bucketOf(CrmTask t, DateTime now)`
- `String? whatsappNumber(String raw)`, `String plainTextToHtml(String text)` (add to `lib/app/core/utils/html_text.dart`)

- [ ] **Step 1: Write failing tests** with these assertions:

```dart
expect(CrmTask.fromJson({'name': 42, 'title': 'Call', 'status': 'Todo'}).name, '42');
expect(CrmTask.fromJson({'name': 1, 'title': 'x', 'status': 'Todo'}).allDay, isFalse); // field absent
expect(newLeadPayload(owner: 'a@x', values: {'first_name': 'Ali', 'email': ''}),
    {'lead_owner': 'a@x', 'first_name': 'Ali'}); // blanks dropped
expect(stageError(lost), 'Choose a reason');
expect(stageError(lost, lostReason: 'Other'), 'Add a note for "Other"');
expect(stageError(lost, lostReason: 'Pricing'), isNull);
expect(bucketOf(dueAt(9), at(10)), TaskBucket.overdue);     // same day, time passed
expect(bucketOf(allDayToday, at(10)), TaskBucket.today);    // all-day is not overdue today
expect(whatsappNumber('+971 50 123 4567'), '971501234567');
expect(whatsappNumber('050 123 4567'), '971501234567');
expect(whatsappNumber('00966 50 123 4567'), '966501234567');
expect(whatsappNumber('123'), isNull);
expect(plainTextToHtml('a < b\nc'), '<p>a &lt; b</p><p>c</p>');
```

  Timeline: a five-item message parses; an unknown `activity_type` is skipped; `other_versions` and `other_notes` are flattened; a message that is not a list gives an empty timeline.
- [ ] **Step 2:** `flutter test test/unit/crm_models_test.dart test/unit/crm_logic_test.dart`. Expected: compile failure.
- [ ] **Step 3: Implement.** Phone rule: keep digits; drop a leading `00`; a ten-digit number starting `0` becomes `971` + the rest; fewer than eight digits is `null`. Datetimes are the server's wall-clock time, as elsewhere in the app.
- [ ] **Step 4:** Same command. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): models and rules for leads, deals and tasks`.

### Task 2: Provider

**Files:** Create `crm_provider.dart`. Test: `test/unit/crm_provider_test.dart`, faking `ApiProvider`.

**Interfaces — Produces** `CrmProvider` with:
- `Future<Response> list(String doctype, {required List<String> fields, int limit = 20, int limitStart = 0, Map<String, dynamic>? filters, Map<String, dynamic>? orFilters, String orderBy = 'modified desc'})`
- `get(doctype, name)`, `create(doctype, data)`, `update(doctype, name, data)`, `delete(doctype, name)`, each `Future<Response>`
- `Future<List<CrmStatus>> statuses(String doctype)`, for `CRM Lead` or `CRM Deal`; cached for the provider's life
- `Future<List<String>> lostReasons()`, `Future<CrmTimeline> timeline(String name)`
- `Future<String> convertToDeal(String lead)`, `Future<String> createDeal(Map<String, dynamic> doc)`
- `Future<List<User>> crmUsers()`

- [ ] **Step 1: Write failing tests:** `convertToDeal` posts exactly `{'lead': 'CRM-LEAD-1', 'if_converted': 'Return Existing'}`; `createDeal` uses `jsonBody: true`; `statuses` orders by `position asc` and hits the server once for two calls; a failed `statuses` call is not cached; `crmUsers` returns the second list.
- [ ] **Step 2:** `flutter test test/unit/crm_provider_test.dart`. Expected: compile failure.
- [ ] **Step 3: Implement.** Errors propagate; controllers turn them into text with `lib/app/data/utils/frappe_server_messages.dart`.
- [ ] **Step 4:** Same command. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): provider for Frappe CRM calls`.

### Task 3: Routes, permissions, drawer and search

**Files:** Modify `app_routes.dart`, `app_pages.dart`, `permission_entries.dart`, `workspace_menu.dart`, `app_nav_drawer.dart:423`. Create the three modules' bindings and placeholder screens. Test: extend `test/unit/workspace_menu_test.dart`, `global_search_targets_test.dart`, `form_binding_self_registration_test.dart`.

**Interfaces — Produces:** `AppRoutes.CRM_LEAD`, `CRM_LEAD_FORM`, `CRM_DEAL`, `CRM_DEAL_FORM`, `CRM_TASK`, `CRM_TASK_FORM`; form arguments `{'name': …, 'mode': 'view' | 'new'}`; `kCrmPermissions`; `String navGroupLabel(String title)`.

- [ ] **Step 1: Write failing tests:** `navGroupLabel('FCRM') == 'CRM'` and `navGroupLabel('Stock') == 'Stock'`; with the server module `FCRM`, all three entries are in one group; `searchTargetForDoctype('CRM Lead')!.route == AppRoutes.CRM_LEAD_FORM`, likewise for deals; `CRM Task` is registered but not `discoverable` (its name is a bare number); each form binding registers `CrmProvider` by itself.
- [ ] **Step 2:** Run the three files. Expected: the new cases fail.
- [ ] **Step 3: Implement.** Catalog group `'FCRM'`, relabelled only where the drawer draws the title. `kCrmPermissions` holds read, create and write for `CRM Lead`, `CRM Deal` and `CRM Task`; add it to `kAppPermissions`. A site without Frappe CRM answers the probe with an error, which `PermissionService` already treats as no access, so nothing shows.
- [ ] **Step 4:** Run the three files plus `permission_service_server_fallback_test.dart`. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): routes, permissions and drawer entries`.

### Task 4: Lead list

**Files:** `lead/crm_lead_controller.dart`, `lead/crm_lead_screen.dart`. Test: `test/unit/crm_lead_controller_test.dart`, `test/widget/crm_lead_screen_test.dart`. Pattern: `lib/app/modules/selling/sales_order/`.

**Interfaces — Produces:** `CrmLeadController`: `RxList<CrmLead> leads`, `RxMap<String, dynamic> activeFilters`, `RxList<CrmStatus> stages`, `fetchLeads({bool isLoadMore, bool clear})`, `refreshLead(String name)`.

- [ ] **Step 1: Write failing tests:** the first request filters `converted = 0` and carries **no** owner filter; search covers `lead_name`, `organization`, `mobile_no` and `email`; a slow answer to an old search does not replace the new one; `refreshLead` drops a row on 403 or 404; stage chips follow `position`. Widget: end marker, scrollbar and bottom inset present; empty state differs with and without filters; New is hidden without create permission; no overflow at 2.0 text scale, in light and dark.
- [ ] **Step 2:** Run both files. Expected: failure.
- [ ] **Step 3: Implement** to the list conventions. Map a stage's `color` to the `AppColors` ramp with neutral as fallback; ink and tint follow the StatusPill rule.
- [ ] **Step 4:** Run both files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): lead list`.

### Task 5: Lead form

**Files:** `lead/form/*`, `widgets/crm_stage_sheet.dart`. Test: `test/unit/crm_lead_form_controller_test.dart`, `test/widget/crm_lead_form_screen_test.dart`, `test/widget/crm_stage_sheet_test.dart`.

**Interfaces — Produces:** `CrmLeadFormController`: `load()`, `save()`, `changeStage(CrmStatus, {String? lostReason, String? lostNotes})`, `reassign(String user)`, `RxBool isSaving`. `Future<StageChoice?> showCrmStageSheet({required List<CrmStatus> stages, required String current, required Future<List<String>> Function() lostReasons})`, reused by deals.

Fields: first name (required), last name, organisation, job title, mobile, phone, email, website, source, industry, territory. Source, industry and territory use the existing link picker.

- [ ] **Step 1: Write failing tests:** a new lead is sent with `lead_owner` = the signed-in user; an update sends only changed fields plus `modified`; a refused save (409, or 417 with a server message) keeps the typed text, stays dirty and shows the server's words; a second `save()` while saving sends nothing; choosing a Lost stage asks for a reason and sends nothing until `stageError` is null; reassigning to someone else, then 403 on reload, closes the form with "Reassigned to <name>".
- [ ] **Step 2:** Run the three files. Expected: failure.
- [ ] **Step 3: Implement** to the form conventions. Leaving with unsaved text asks first.
- [ ] **Step 4:** Run the three files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): create, edit, stage and reassign a lead`.

### Task 6: Deals and conversion

**Files:** `deal/*`; modify the lead form. Test: `test/unit/crm_deal_controller_test.dart`, `test/unit/crm_deal_form_controller_test.dart`, `test/widget/crm_deal_screens_test.dart`.

**Interfaces — Consumes:** `showCrmStageSheet`, `CrmProvider.convertToDeal`, `createDeal`. **Produces:** `CrmDealController`, `CrmDealFormController`, `CrmLeadFormController.convert()`.

Editable: next step, deal value, expected deal value, expected closing date, probability, source, territory. A new deal takes organisation name, contact first name, mobile, email and stage.

- [ ] **Step 1: Write failing tests:** the Open quick filter uses the names of stages whose `type` is not Won or Lost; `convert()` twice in a row sends one request; when the first request times out, a second `convert()` opens the deal the server returns; Convert is hidden on a converted or Lost lead; a new deal carries `deal_owner`; "Expected deal value is required." from the server is shown as is, with the typed text kept.
- [ ] **Step 2:** Run the three files. Expected: failure.
- [ ] **Step 3: Implement.** Confirm text: "Convert to a deal? If this email or number already belongs to a contact, that contact is used." On success, replace the lead form with the deal form.
- [ ] **Step 4:** Run the three files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): deals and lead conversion`.

### Task 7: Activity and notes tabs

**Files:** `widgets/crm_activity_tab.dart`, `crm_notes_tab.dart`, `crm_note_sheet.dart`; modify both forms. Test: `test/unit/crm_timeline_controller_test.dart`, `test/widget/crm_activity_notes_test.dart`.

**Interfaces — Produces:** `CrmTimelineController({required String doctype, required String name})` with `Rx<CrmTimeline> timeline`, `load()`, `saveNote({String? name, required String title, required String text})`, `deleteNote(String name)`. Registered with `tag: '$doctype/$name'`.

- [ ] **Step 1: Write failing tests:** the timeline loads when a tab first opens, not with the form; a note is saved with `reference_doctype`, `reference_docname` and HTML content; an empty title falls back to the first line, at most 60 characters; a failed save keeps the sheet open with its text; a failed timeline shows Retry and leaves Details usable; opening an existing note and closing it unchanged sends nothing, so Desk formatting survives.
- [ ] **Step 2:** Run both files. Expected: failure.
- [ ] **Step 3: Implement.** Deleting asks first.
- [ ] **Step 4:** Run both files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): activity and notes on leads and deals`.

### Task 8: Tasks

**Files:** `task/*`, `widgets/crm_tasks_tab.dart`; modify `home_controller.dart` (`fetchUpcomingTodos`). Test: `test/unit/crm_task_controller_test.dart`, `test/widget/crm_task_screens_test.dart`, `test/unit/home_controller_actionable_test.dart`.

**Interfaces — Consumes:** `bucketOf`, `CrmProvider.crmUsers`. **Produces:** `CrmTaskController.setDone(CrmTask t, bool done)`, `CrmTaskFormController`; the form also accepts `{'reference_doctype': …, 'reference_docname': …}` for a new task.

- [ ] **Step 1: Write failing tests:** the list asks for `assigned_to` = me and status not in `Done`, `Canceled` (a view of my work, not a permission rule); buckets appear in the order Overdue, Today, Upcoming, No date; a new task defaults to me and to the record it was opened from; a date without a time cannot be saved ("Choose a time to get a reminder"); a failed tick restores the row; an all-day task shows its date only; a 404 shows "This task no longer exists". Dashboard: the ToDo request carries `'reference_type': ['not in', ['CRM Lead', 'CRM Deal', 'CRM Task']]`.
- [ ] **Step 2:** Run the three files. Expected: the new cases fail.
- [ ] **Step 3: Implement.** The dashboard change stops every assigned lead from taking a place in the Tasks strip. The To Do screen itself is unchanged.
- [ ] **Step 4:** Run the three files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): tasks with due times`.

### Task 9: Call and WhatsApp

**Files:** `crm_contact_launcher.dart`, `widgets/crm_call_outcome_sheet.dart`; modify both forms and `storage_service.dart`. Test: `test/unit/crm_contact_launcher_test.dart`, `test/widget/crm_call_outcome_sheet_test.dart`.

**Interfaces — Produces:** `CrmContactLauncher({Future<bool> Function(Uri)? launch})` with `call(ContactTarget)`, `whatsapp(ContactTarget)`; `ContactTarget {String doctype, String name, String number}`; `StorageService.getCrmOwnNumber(String user)`, `saveCrmOwnNumber(String user, String value)`.

- [ ] **Step 1: Write failing tests:** Call opens `tel:`, WhatsApp opens `https://wa.me/971501234567`; no number, or `whatsappNumber` null, disables the button; a failed launch shows a message and offers no log; the sheet appears once on return to the app; dismissing it saves nothing; a call saves a `CRM Call Log` with a non-empty unique `id`, `from`, `to`, `type: 'Outgoing'`, `status`, `caller`, `start_time` and the reference fields; the typed outcome is saved as an `FCRM Note`, never on the call log.
- [ ] **Step 2:** Run both files. Expected: failure.
- [ ] **Step 3: Implement.** Outcomes: Answered (`Completed`), No answer (`No Answer`), Busy (`Busy`). `from` is required by the server: use the user's `mobile_no`, else ask once and remember it per user. WhatsApp saves a note only. Return to the app is `AppLifecycleState.resumed` after a launch.
- [ ] **Step 4:** Run both files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): call and WhatsApp with outcome logging`.

### Task 10: Open a reminder push

**Files:** Modify `lib/app/data/services/push_service.dart`. Test: `test/unit/push_service_test.dart`.

**Interfaces — Produces:** `PushOpen.route` (`String?`), replacing `opensPosUpload`; `const kCrmChannelId = 'crm'`.

- [ ] **Step 1: Write failing tests:** doctype `CRM Task`, name `42` opens `CRM_TASK_FORM`; `CRM Lead` and `CRM Deal` open theirs; an unknown doctype opens nothing; a push that launched the app waits for sign-in and Home, then opens once; every existing POS Upload test still passes.
- [ ] **Step 2:** `flutter test test/unit/push_service_test.dart`. Expected: the new cases fail.
- [ ] **Step 3: Implement.** Create Android channel `crm`, "CRM follow-ups", high importance. No role check. The existing Push switch covers it.
- [ ] **Step 4:** Same command. Expected: all pass.
- [ ] **Step 5: Commit** `feat(crm): open follow-up reminders`.

### Task 11: n8n reminder sender

**Repository:** `erp-scripts`, in a **new worktree**: the main checkout has another session's uncommitted work. **Files:** `crm-reminders/README.md`, `n8n/build.py`, `n8n/*.js`, `n8n/crm-reminders.json`, `tests/run.cjs`. Pattern: `pos-upload-new/`.

Flow, every five minutes: read `CRM Notification` where `type = Reminder`, created in the last 30 minutes → skip names already sent → re-read the `CRM Task` in `notification_type_doc` → read enabled `Mobile Push Device` rows for `to_user` → send → disable dead tokens.

`mobile_push_recipients` finds devices by role, so it cannot address one person. Read the device rows directly with the ERP credential the push workflows already use; that needs no server change.

- [ ] **Step 1: Write failing tests** in `tests/run.cjs`: one notification to a user with two phones gives two messages; the same name in the next run gives none; a task now `Done`, `Canceled` or reassigned gives none; a user without a phone gives none and no error; `data` is `{doctype: 'CRM Task', name: '42', event: 'Reminder'}`, all strings; channel `crm`; title `Follow-up due`; the body is the plain `message`, without HTML.
- [ ] **Step 2:** `node crm-reminders/tests/run.cjs`. Expected: failure.
- [ ] **Step 3: Implement** and build the workflow **inactive**, with the shared error workflow set. Remember sent names for two days.
- [ ] **Step 4:** Same command. Expected: all pass.
- [ ] **Step 5: Commit.** Import and activation wait for the product owner's approval and the CRM upgrade.

### Task 12: Check on erp-testing, document, release

Needs the CRM upgrade on erp-testing, plus a Sales User and a Sales Manager account there.

- [ ] **Step 1: Server check as the Sales User, not an administrator.** Record results in the module doc: exact CRM version; every call in the table above; the server module of `CRM Lead`; whether the ToDo `not in` filter keeps rows with an empty `reference_type`; whether finishing a task closes its ToDo; which roles may create a `CRM Call Log`.
- [ ] **Step 2: Visibility check.** Salesperson A cannot open B's lead, task or note by name. With the hierarchy on, the manager sees A's records and not those of another team.
- [ ] **Step 3: Phone check** with a build labelled "Multimax Smoke": create a lead, change stage, add a note, call, convert, finish a task; a reminder arrives with the app open, in the background and closed. Light and dark. Repeat the push on an iPhone.
- [ ] **Step 4: Documentation.** Create `docs/crm_module.md`; add it to the `CLAUDE.md` list; add `crm` to the "Call only standard … methods" rule; correct the brief where the server differs.
- [ ] **Step 5:** `flutter analyze` (no new issues), then `flutter test` once (all pass).
- [ ] **Step 6: Release** only on the product owner's word, following `docs/versioning_conventions.md`. New module, so MINOR.

## Build order

1 → 2 → 3 → 4 → 5 → 6 → 7 → 8 → 9 → 10 → 12. Task 11 is independent and can run beside any of them. Only Tasks 11 (activation) and 12 wait for the server.

Before launch, outside this plan: the CRM upgrade on live, the Sales Hierarchy entries and a role check. The import of open leads gets its own plan once the spreadsheets are available.
