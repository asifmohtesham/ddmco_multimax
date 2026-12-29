# Server-driven workflow actions

The app shows the actions of a document's Frappe Workflow exactly as the server
offers them, and draws each action's form from a description stored on the
workflow itself. Adding, removing or renaming an action, adding a state, or
giving an action a driver, reason or name input is a server change only: no app
release.

Used today by **POS Upload** (workflow *POS Upload Delivery*). The workflow
records, scripts and runbook live in the private `erp-scripts` repository,
`pos-upload-delivery/` (see `docs/erp_scripts_repository.md`).

## Where the description lives

Three Custom Fields on the standard **Workflow Transition** child table
(`erp-scripts` records `15`–`17`):

| Field | Type | Meaning |
|---|---|---|
| `custom_action_inputs` | Code (JSON) | The inputs to ask for, as a JSON list in Frappe field format. Empty = plain confirmation. |
| `custom_action_help` | Small Text | The explanation shown on the action's sheet. Empty = "It moves to *next state*." |
| `custom_action_icon` | Select | The button icon: `forward`, `undo`, `done`, `close`, `local_shipping`, `storefront`, `assignment_return`, `task_alt`. Unknown or empty = arrow. |

Desk shows them in the Workflow's transition rows. A user with two allowed roles
gets one transition row per role from Frappe; fill both rows the same way.

### Input format

```json
[
  {"fieldname": "pos_delivery_driver", "label": "Driver", "fieldtype": "Link",
   "options": "Driver", "reqd": 1, "filters": {"status": "Active"},
   "options_method": "pos_upload_delivery_drivers"},
  {"fieldname": "pos_delivery_reason", "label": "Return Reason",
   "fieldtype": "Select", "options": "Late\nRejected\nOther", "reqd": 1},
  {"fieldname": "pos_delivery_collected_by", "label": "Collected by (optional)",
   "fieldtype": "Data", "length": 140}
]
```

| Key | Used for |
|---|---|
| `fieldname` | The key the value is sent under, in the `doc` of `frappe.model.workflow.apply_workflow`. The workflow's server task reads it from the request. |
| `label`, `description`, `default`, `reqd` | As in a DocField. |
| `fieldtype` | `Data`, `Small Text`, `Select` or `Link`. Anything else makes the action **unsupported** in that app version (see below). |
| `options` | Select: choices, one per line, or a list of strings or `{value, label}`. Link: the DocType. |
| `length` | Data / Small Text: longest value. |
| `filters` | Link: filters for the standard Link search. |
| `options_method` | Link: a method returning `{options: [{value, label}], default}`. The app calls it only if it is in `PosUploadProvider.optionMethods` (today `pos_upload_delivery_drivers`, a site method the app already called; CLAUDE.md forbids new ones). Any other name falls back to the standard Link search, without a default. |

A `Link` input is the app's standard Link field: a tap opens the bottom sheet with search, which
lists the name with the ID below and finds either. It searches the choices already loaded; the
standard Link search loads at most 200. A `Select` input is a dropdown.

## What the app calls

All standard frappe methods, on v15 and v16:

- `frappe.model.workflow.get_transitions` — the actions, already filtered by
  role and transition condition; each row carries the custom fields.
- `frappe.desk.search.search_link` — Link choices (v16 returns `message`, v15
  `results`; both are read).
- `frappe.model.workflow.apply_workflow` — applies the action with the inputs.
- `frappe.desk.form.load.getdoctype` — its `__workflow_docs` gives the Workflow
  States and their `style`, once per app run.

Verified on staging (Frappe 16.60) on 2026-12-06 with the Administrator key:
the custom fields come back in `get_transitions` and in `__workflow_docs`.
Not yet checked as an ordinary Delivery Dispatcher.

## App behaviour

- **Every action the server offers is shown**, in server order, once per name.
  The app no longer filters actions by state (Revert to Pending is removed from
  Out for Delivery and Delivered on the server, not in the app).
- **Unsupported input** (unknown field type, bad JSON, duplicate fieldname): the
  button still shows; tapping it explains the problem ("Update the app to use
  it" or "Ask an administrator to fix the workflow") and sends nothing.
- Success message: "*Action* recorded: now *status*". Errors show the server's
  message.
- **States**: built-in POS Upload statuses keep their Desk list colours. A state
  added on the server gets a filter chip (before Cancelled) and the colour of its
  Workflow State style: Primary blue, Info cyan, Success green, Warning orange,
  Danger red, otherwise grey.
- **Timeline**: shows recorded actions by name; steps named like a coloured
  status (Out for Delivery, Delivered, Delivery Return) as pills, others as text
  with the status they led to.

Code: `lib/app/data/models/workflow_action.dart`,
`lib/app/modules/global_widgets/workflow_action_sheet.dart`,
`PosUploadProvider` (`getDeliveryActions`, `getActionInputOptions`,
`applyDeliveryAction`, `loadWorkflowStates`), `PosUploadFormController.runDeliveryAction`.

The form shows all actions in the Next step card. The first one in the server's order with a
forward icon is the main one, and is also in the bar that stays while scrolling: see
`pos_upload_form.md`. An action without an icon works, but is never the main one.

## Adding an action on the server

1. Add the transition rows (one per allowed role) and, if new, the Workflow
   Action Master.
2. Fill `custom_action_inputs` / `custom_action_help` / `custom_action_icon`.
3. Teach the workflow's server task (`workflow-action.py`, its `edges`) the new
   action and validate its inputs there; the app only collects them.
4. Desk's client script (`pos-upload.js`) still has its own prompts for the
   driver actions and Pick up; a new input-taking action needs one there too
   until Desk reads the same description.

### Example: Cancel and Reopen

Added this way, with no app release. **Cancel** (Stock Manager; from Pending,
In Progress and To Deliver; icon `close`) asks for a required Small Text
`pos_delivery_cancel_reason` (140 characters) and moves the POS Upload to
Cancelled. **Reopen** (Stock Manager; from Cancelled; icon `undo`) is a plain
confirmation back to Pending. The server refuses both while a submitted Delivery
Note or Material Issue stands for the upload, and the app shows that message.
The timeline shows the reason from the Version audit. Neither sends an alert.

## Still needs an app release

- A new input type (photo, signature, scan, location, table).
- A new options method.
- New phone behaviour (scan to confirm, offline queueing).
- Workflow actions on another DocType's form.
- A change to the audit comment format the timeline parses.

## Rollout order

Server first, then the app: an app with this code against a server without the
custom fields shows the driver actions as plain confirmations, which the server
then refuses ("Select an active Driver."). Apps up to 2.72 ignore the new fields
and keep working; `pos_upload_delivery_drivers` still returns its old
`drivers` / `default_driver` keys for them.
