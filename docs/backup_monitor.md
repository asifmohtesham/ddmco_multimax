# Backup card and alerts

The Dashboard shows a backup card to users who can read the ERP DocType **Backup Log** (System
Manager and the role Backup Monitor). The n8n workflow "Backup Monitor" writes one row per backup
each morning after looking at the files in Google Drive. The workflow, rules, ERP records and
go-live steps are in the private `erp-scripts` repository, `backup-monitor/`.

There are three rows a day: the two backups, and **Test Restore**, the result of the weekly test
restore. Its row is rewritten daily, so the 26-hour rule below also holds for it.

- `lib/app/data/models/backup_status.dart` — row model, health and wording.
- `lib/app/modules/home/widgets/dashboard_backup_card.dart` — the card.
- `HomeController.fetchBackupStatus` — standard list read, only with Backup Log access. A site
  without the DocType, or a user without access, sees no card.

Rules:

- The card sits above the scan card when a backup needs attention, and above Today's pulse when all is well.
- A result older than 26 hours is never shown as OK: "Not checked since …" means the monitor stopped.
- An unknown status counts as a warning, never as OK.
- The app holds no role list. ERP permissions decide who sees the card; the n8n workflow decides who gets a push.
- Backup pushes use the Android channel `backups`. Older app versions show them on "POS delivery".
  Tapping one opens the app.
