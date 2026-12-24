# CRM module: scope brief

Agreed with the product owner on 2026-12-25. Nothing is built yet. Build plan:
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
  The exact version is still to be read with a login.
- `crm.permissions.org_hierarchy` is present. A Sales User sees records they own or are assigned.
  A Sales Manager outside the hierarchy sees everything.
- In v16.3.0 source, Sales User has read, write and delete on every `CRM Task` and `FCRM Note`.
  v16.10.0 makes them follow their lead or deal. Notes and tasks attached to a call log stay
  readable by every sales user even after that.
- v16.10.0 also creates follow-up reminders itself, up to 15 minutes before a task's due time. n8n only
  has to push them. v16.3.0 and v15.1.3 do not have this.

## Launch gates

1. Frappe CRM upgraded to v16.10.0 or later on erp-testing, tested, then live.
2. Sales Hierarchy turned on and filled in; roles checked, so that only real managers have Sales Manager.
3. Smoke test as an ordinary salesperson and as a manager, never only as an administrator.

## Build rules

- DocTypes: `CRM Lead`, `CRM Deal`, `CRM Task`, `FCRM Note`, `CRM Organization`, `Contact`.
  These are not ERPNext's `Lead` and `Opportunity`.
- Convert with `crm.fcrm.doctype.crm_lead.crm_lead.convert_to_deal`; do not rebuild the logic in the app.
- `CLAUDE.md` allows only frappe / erpnext / hrms methods. This module adds standard `crm` methods;
  update that rule when it ships.
- Hide the module where the site has no CRM or the user has no access.
- The app must not fake visibility rules. The server decides what a user can read.

## Known limits

- A salesperson cannot be warned that a colleague already has the same lead, because they cannot see it.
- Push reminders are only as timely as the n8n check that sends them.

## Still open

- A login or key for erp-testing with a Sales User and a Sales Manager account.
- Who has bench access and when the CRM upgrade can happen.
- The reporting lines for the Sales Hierarchy.
- The lead spreadsheets, and what counts as an "open" lead.
- Whether managers are told about overdue tasks (not in release 1).
- Whether calls should be saved as `CRM Call Log`: managers can count them, but every sales user can see who was called. The outcome text goes in a note.
