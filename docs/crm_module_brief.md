# CRM module: scope brief

Agreed with the product owner on 2026-12-25. Built since, in the app from 2.90.0: how it works and what is left
before launch is in [`crm_module.md`](crm_module.md). Build plan:
[`2026-12-25-crm-module-release-1.md`](superpowers/plans/2026-12-25-crm-module-release-1.md).

## Decisions

| Topic | Decision |
|---|---|
| What | A CRM module inside the Multimax app, on the Frappe CRM already installed on live and erp-testing |
| Users | Account Managers, field sales, sales managers |
| Goals | Win new customers; manage existing customers; quotations to orders; track sales activity |
| Release 1 | Leads, deals, stages, notes, tasks, follow-up reminders |
| Later releases | Existing-customer page, deal to Quotation to Sales Order, manager activity reports |
| Stages | Frappe CRM defaults, always read from the server |
| Visibility | Salespeople see their own records; managers see their team, through CRM Sales Hierarchy |
| Visits | An ordinary CRM task or note. No GPS, no new record type |
| Offline | Online only. A failed save keeps what was typed |
| Calls, WhatsApp | Open the phone's own apps, then offer to log the outcome |
| Reminders | Push through n8n and FCM; the server side chooses recipients |
| Server changes | Frappe CRM's own settings and data only: no custom fields or scripts. The one exception is the CRM upgrade |
| Old leads | Import open ones only, with an owner, on erp-testing first. Separate from the app work |

## Server facts (checked 2026-12-25)

Checked without a login, by comparing replies with those for made-up paths, and by reading the
Frappe CRM source on GitHub. Records, settings and any permission changes on the server were not seen.

- The CRM app is installed on both sites, and both gave the same replies.
- The installed version is older than v16.10.0: `crm.permissions.reference_records` is missing.
  erp-testing runs v16.3.0; live is still to be read with a login.
- `crm.permissions.org_hierarchy` is present. A Sales User sees records they own or are assigned.
  A Sales Manager outside the hierarchy sees everything.
- In v16.3.0 source, Sales User has read, write and delete on every `CRM Task` and `FCRM Note`.
  v16.10.0 makes them follow their lead or deal. Notes and tasks attached to a call log stay
  readable by every sales user even after that.
- v16.10.0 also creates follow-up reminders itself, up to 15 minutes before a task's due time. n8n only
  has to push them. v16.3.0 and v15.1.3 do not have this.

## Checked on erp-testing (2026-12-25, CRM v16.3.0, Frappe 16.60.2)

Every request the module sends was repeated in a script, signed in with a password as two ordinary
Sales Users and one Sales Manager. All test users and records were removed afterwards. The app itself
was then tested on a phone, see [`crm_module.md`](crm_module.md#what-was-tested).

- Leads, deals, stages, lost reasons, notes, tasks, call logs, history and Convert all work with only
  the Sales User role. Converting twice returns the same deal.
- An outdated version is refused with 417 `TimestampMismatchError`; a repeated call log id with 409.
- A call log needs a `from` number. A user can read their own `mobile_no`.
- A deal made with only a contact name has no `lead_name`; the name is in `first_name`/`last_name`.
- `CRM Lead` belongs to the server module `FCRM`.
- The ToDo `not in` filter keeps rows with an empty `reference_type`. Finishing a task leaves its ToDo open.
- **Reassigning does not take the record away.** The former owner stays assigned, so they can still open
  it. The v16.10.0 source for leads does the same.
- With the hierarchy on, the manager sees their own and their team's records, and is refused another
  team's. Without it, a Sales Manager sees everything.
- As expected on v16.3.0, a salesperson can open a colleague's task, note and call log by name. Repeat
  this check after the upgrade; tasks and notes should then be refused.
- CRM Territory is empty, so that field offers no choices.

## Launch gates

1. Frappe CRM upgraded to v16.10.0 or later: rehearsed on a separate copy, then erp-testing and live together.
2. Sales Hierarchy turned on and filled in; roles checked, so that only real managers have Sales Manager.
3. Smoke test as an ordinary salesperson and as a manager, never only as an administrator.

## Build rules

- DocTypes: `CRM Lead`, `CRM Deal`, `CRM Task`, `FCRM Note`, `CRM Organization`, `Contact`.
  These are not ERPNext's `Lead` and `Opportunity`.
- Convert with `crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal`; do not rebuild the logic in the app.
- Besides standard frappe / erpnext / hrms methods, this module may call the CRM app's own `crm` methods.
- Hide the module where the site has no CRM or the user has no access.
- The app must not fake visibility rules. The server decides what a user can read.

## Known limits

- A salesperson cannot be warned that a colleague already has the same lead, because they cannot see it.
- Push reminders are only as timely as the n8n check that sends them.

## Still open

- Whether a former owner should lose a reassigned lead; Frappe CRM keeps them assigned.
- Who has bench access and when the CRM upgrade can happen.
- The reporting lines for the Sales Hierarchy.
- The lead spreadsheets, and what counts as an "open" lead.
- Whether managers are told about overdue tasks (not in release 1).
- Whether calls should be saved as `CRM Call Log`: managers can count them, but every sales user can see who was called. The outcome text goes in a note.
