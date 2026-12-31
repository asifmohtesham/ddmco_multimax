# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Flutter mobile app ("Multimax") for supply-chain operations against a Frappe/ERPNext backend at `https://erp.domain.com`. Covers stock, purchase orders, delivery notes, work orders, job cards, packing slips, manufacturing, and CRM (Frappe CRM leads, deals and follow-up tasks). Primary platform is Android (USB/WiFi device), but configured for iOS, desktop, and web.

## Common Commands

```bash
flutter pub get              # Install/refresh dependencies
flutter analyze              # Lint (analysis_options.yaml, Flutter recommended rules)
flutter test                 # Run all tests (test/ directory)
flutter run -d <device_id>   # Run on device (see .vscode/launch.json for configured devices)
flutter build apk --release  # Android release APK
```

## Architecture

### State Management & DI: GetX

All state is managed with GetX. The core patterns are:

- **Controllers** extend `GetxController`; observables use `.obs` suffix
- **Bindings** (`*_binding.dart`) register controllers/providers via `Get.lazyPut()` per route
- **Screens** extend `GetView<SomeController>` (stateless) and access state via `controller.*`
- **Global services** are registered in `main.dart` with `permanent: true` (survive route changes)
- **Workers** (e.g., `ever(...)`) must be stored in a field and cancelled in `onClose()`

Global services registered at startup: `DatabaseService` (SQLite config), `ApiProvider` (Dio HTTP), `DataWedgeService` (barcode hardware), `ScanService` (scan event router), `AuthenticationController`.

### Routing

Named routes defined in `lib/app/data/routes/app_pages.dart` and `app_routes.dart`. All routes are wrapped with a `Binding`. Default transition: `Transition.fadeIn`; form screens use `rightToLeftWithFade`.

### API Layer

- `ApiProvider` wraps a `Dio` client with a `CookieJar` for session persistence
- `DatabaseService` stores the base URL in SQLite; the app can point at different ERPNext instances
- Feature-specific REST calls live in `lib/app/data/providers/*_provider.dart`

### Server versions

The app must work against ERPNext/Frappe **v15 and v16**. Production runs v16
(Frappe 16.56, ERPNext 16.55, HRMS 16.53 at the last audit). Read
`docs/erpnext_v16_compatibility_audit.md` before adding or changing a server call.

- Never branch on the server version; send a form both accept, or fall back on
  what the server answers. The one version check is
  `ApiProvider.stockBalanceUsesListFilters`, and it compares the major first.
- v16 has no `get_roles` and (from 16.56) no whitelisted workspace endpoint.
  Roles and workspace pages fall back to the boot data Desk embeds in its page:
  `ApiProvider.getDeskHtml` (one shared, short-lived download) parsed by
  `deskBootFromHtml` in `workspace_menu.dart`.
- Call only standard frappe / erpnext / hrms methods, never a site's own
  Server Script. The CRM module also calls the Frappe CRM app's own `crm`
  methods, all in `CrmProvider`; not every site has that app.
- A check as an administrator proves little: a System Manager's roles come from
  the User document and bypass the fallbacks. Test as an ordinary user.

### Module Structure

Each of the 16 feature modules under `lib/app/modules/` follows this pattern:

```
module_name/
  module_name_binding.dart       # GetX dependency registration
  module_name_screen.dart        # List/overview UI (GetView)
  module_name_controller.dart    # Business logic, pagination, search
  form/
    module_name_form_screen.dart
    module_name_form_controller.dart
  widgets/                       # Module-scoped reusable widgets
```

Shared form components (used across modules) live in `lib/app/modules/global_widgets/`.

### Barcode / Hardware

`DataWedgeService` opens a native EventChannel to the Android DataWedge service. `ScanService` receives raw scan events and exposes `lastScan` as an observable. Feature controllers subscribe via a `BarcodeListenerMixin` or `ever()` worker. DataWedge is registered in `main.dart` (not in bindings) so the stream persists across navigation.

### Key Shared Widgets

- `DocTypeListHeader` — standard AppBar for list screens; see `docs/app_bar_conventions.md`
- `ItemSheet` — bottom-sheet for inline item selection within form screens
- `RackField` / `SharedRackField` — warehouse rack picker (universal delegate pattern)
- `LinkFieldWidget` + `showLinkSearchSheet` / `LinkSearchSheet` — every field of type `Link` is this field and opens the bottom sheet with search, never a dropdown. When the value is an opaque ID, show its title first and the ID below (`titleOf`, `subtitleOf`). A dropdown is for `Select` only
- `DocTypeGuard` — wraps a widget and hides it when the user lacks access to a DocType
- `DocumentPrintButton` / `startDocumentPrint` — print any DocType through the ERP's print formats (server-chosen formats, Role Permission Manager decides who may print); see `docs/document_printing.md`
- `AsyncIconButton` / `AsyncFilledButton` — action controls that bake in spinner + disabled state + repaint-safe loading feedback (see Async feedback below)

### Async feedback

Any control that triggers async work (network/disk/heavy compute) MUST give immediate loading feedback. Prefer `AsyncIconButton` / `AsyncFilledButton` (`lib/app/modules/global_widgets/async_action_buttons.dart`), driven by a controller `RxBool` busy flag that the controller sets and clears in a `finally`, with a re-entrancy guard (`if (busy.value) return;`) before launching the work.

When hand-rolling instead of using those widgets, three things must hold:

- **Disabled + guarded** while in flight, so a double-tap can't fire duplicate work.
- **Actually repaints.** Beware render layers that skip rebuilds for content-only changes — a `SliverPersistentHeader` whose `shouldRebuild` keys on action *count* will not repaint an icon→spinner swap. Wrap the reactive control in its own `Obx`.
- **Visible.** A bare `CircularProgressIndicator` renders in `colorScheme.primary` (maroon) and is invisible on the solid-maroon form header. Use `colorScheme.onPrimary` (or the ambient `IconTheme` colour) on primary-coloured surfaces. `AsyncFilledButton` is disabled while busy, so its spinner defaults to the button's disabled foreground (else `onSurface`), not white on the grey disabled fill; a style that keeps the button coloured while busy sets `disabledForegroundColor`.

Verify by toggling the flag in a widget test or on-device — a clean `flutter analyze` proves nothing here.

### Server error messages

Anything caught from a server call is shown through `lib/app/data/utils/frappe_error.dart`, never as `'$e'` or a cut of `exception` (its text holds HTML and colons of its own, so `split(':').last` loses the reason):

- Snackbar: `GlobalSnackbar.failure(e, 'Save failed')` or `AppNotification.failure(...)`. Bold title (the server's, such as "Insufficient Stock", else the action), then the full reason; longer text stays up longer and can be closed.
- Banner or inline text: `readFrappeError(e, 'Save failed').text`; `.message` alone where the place already names what failed (`GlobalDialog.showError`, a field's error).
- `_server_messages` comes first, then `exception`. A 5xx shows only its error type, except read-only mode. An `Exception('…')` the app throws is shown as written; any other Dart error gives "Something went wrong".

## List / report screen conventions

Any vertically-scrollable result list (list screens, report screens) MUST:

- **Scrollbar.** Wrap the `CustomScrollView`/`ListView` in a `Scrollbar` sharing a single `ScrollController` with the scroll view — users need a scroll-position indicator on long result sets. (No screen did this before the POS & DN Item Rate report; it is now the standard.)
- **Clear the system nav bar.** The last item must not sit under the Android gesture/nav bar. Read `MediaQuery.of(context).padding.bottom` once and add it to the trailing padding or footer (see `delivery_note_screen` and the POS & DN Item Rate report).
- **End-of-list marker.** End the list with an "End of list" marker so the user knows they've reached the bottom. **Report** lists put a totals summary there — sum the quantity columns, **never** rate columns (summing rates across items is meaningless).

## Contrast / colour usage

Never hardcode surface or ink colours — they break in the other theme mode. The rules (enforced by `test/unit/theme_contrast_test.dart` and the dark-mode widget tests):

- **Surfaces**: bottom sheets, cards, and input fills use `context.scheme.fg` / `colorScheme.surface` / `scheme.subtle` — never `Colors.white` or `grey.shade50/100`. A hardcoded white sheet renders theme-default text invisible in dark mode (~1.1:1).
- **Inks**: body text `scheme.text`/`onSurface`, secondary text `scheme.textMuted` (AA at all sizes), decorative icons only `scheme.textSubtle`. Never `Colors.black87`, `Colors.grey`, or `grey.shadeX` as text.
- **Status colours as text**: use the `AppColors` ramp — x700 in light mode, x300 in dark (`isDark ? AppColors.orange300 : AppColors.orange700`). The x500 bases and material shades (`green.shade600`, `amber.shade700`) fall below 4.5:1 on light surfaces.
- **Status tints**: fill = `x500.withValues(alpha: 0.13)` over the surface, border ≈ alpha 0.35 — the StatusPill convention. Never pastel `shade50` fills (light islands in dark mode).
- **Filled buttons/snackbars on status colours**: fill with x700 + white foreground (all ≥4.9:1). White-on-`orange.shade700` is 2.9:1; white-on-`amber.shade700` is 1.75:1.

## Status wording

A title, label or step that names a document's status uses the status exactly as the server has it
(`To Deliver`, not "Ready to deliver"; `Out for Delivery`, not "On the way"). An instruction for
what to do next ("Prepare the Delivery Note") is not a status and keeps its own words.

## Temporary files

Temporary files and scripts use a `temp_` prefix, never an arbitrary one such as `zz_`. Delete them before the full test run and never commit them.

## Versioning

Every version bump MUST follow `docs/versioning_conventions.md` — read it each time.
Do **not** default to a PATCH bump; historically features were mis-shipped as PATCH.

`pubspec.yaml` `version: X.Y.Z+B` — `X.Y.Z` is semver; `B` is the Play Store `versionCode`
and **always increments by 1** on every release (independent of semver).

Decide the semver field by analysing everything since the last tag — commit prefixes
**and** the actual diff:

```bash
LAST=$(git describe --tags --abbrev=0)
git log --pretty='%s' "$LAST..HEAD" && git diff --stat "$LAST..HEAD"
```

- Any breaking change (`feat!`/`fix!`/`BREAKING CHANGE:`, or backend/workflow incompatibility) → **MAJOR** (`X+1.0.0`).
- Else any `feat:` (new module/screen/report/flow) → **MINOR** (`X.Y+1.0`).
- Else fixes/polish/refactor/docs/chore only → **PATCH** (`X.Y.Z+1`).
- **Highest level wins**; MINOR resets PATCH to 0, MAJOR resets both. The diff overrides a
  mislabeled commit (a `fix:` that adds a `lib/app/modules/**` module is a feature → MINOR).

`dart run tool/bump_version.dart` classifies the range and proposes the next version
(dry-run; `--write` applies it; `--major/--minor/--patch` override the classification).

## Codebase Docs

The `docs/` folder contains important design and architecture notes:

- `docs/versioning_conventions.md` — semver bump procedure (diff-driven; MAJOR/MINOR/PATCH + build-number rules)
- `docs/app_update_prompt.md` — Google Play and App Store update prompts, installer gating, throttling and store testing
- `docs/erpnext_v16_compatibility_audit.md` — live v16 audit (15 November 2026): what broke, how each fix serves v15 and v16, what was verified, what was not, and the smoke test for a new server version
- `docs/app_bar_conventions.md` — AppBar/header standards for list vs. form screens
- `docs/screen_redesign_plan.md` — layouts chosen from the Frappe Sketch prototypes (27 December 2026) for Home, POS Upload, Delivery Note, Packing Slip, Stock Entry and CRM Lead: open decisions, order of work, what each screen must keep
- `docs/recent_searches.md` — Search overlay history, per-user storage, and screen scoping
- `docs/stock_entry_flow.md` — Dual-rack (source/target) logic for Stock Entry
- `docs/STATEFUL_WIDGET_AUDIT.md` — Known widget lifecycle issues (orphaned Workers, setState conflicts)
- `docs/pos_delivery_note_item_rate_report.md` — POS and Delivery Note Item Rate Desk Script Report + Client Script (customer-code ↔ item-code mapping): join model, statuses, filters and gotchas; the code is in `erp-scripts`
- `docs/pos_upload_customer_item_links.md` — POS Upload `customer_link` beside the imported customer, and a line's Items from Delivery Note rows (Invoice Serial Number): how the ERP fills the link, what the app reads, how to fix an unmatched upload; source in `erp-scripts` `pos-upload-links/`
- `docs/pos_upload_form.md` — POS Upload form (Stage track): track, Next step card, how the main action is picked, tabs, the pinned bar while scrolling, code map
- `docs/pos_upload_dashboard.md` — POS Upload Dashboard (sales by Account Manager, top items, change against the period before, top 10 customers' share, Sales Person targets, customers who stopped buying): customer matching, "Not assigned", like-with-like comparison, report contract and backward compatibility, roles and rollout
- `docs/pos_upload_open_age.md` — "Open > 30 days" quick filter on the POS Upload list (open = not Delivered/Completed/Cancelled, age from `date`, oldest first, server-wide count and total) and its Desk twin, the Script Report "Open POS Uploads by Age"
- `docs/suppliers_by_item_report.md` — Suppliers by Item Desk Script Report: filters, tree and rate contract, app entry points; the Python and JavaScript are in `erp-scripts`
- `docs/server_driven_workflow_actions.md` — workflow actions come from the server: Workflow Transition custom fields describe each action's inputs, help and icon; what still needs an app release; rollout order
- `docs/erp_scripts_repository.md` — Desk-only ERP material (Server / Client Scripts, Script Report source, POS Upload delivery workflow, mobile push, Item Image field, Batch-Wise Balance History - Custom) lives in the private `erp-scripts` repository; table of what moved where
- `docs/sales_order_delivery_flow.md` — Dashboard Sales Order → scan-to-pick Delivery Note (SO line binding, caps, resume, v16 CSRF)
- `docs/items_from_photos.md` — Items from Photos (share/drag/choose label photos → reviewed Excel/PDF with stock): every screen, message, rule, platform route (Android, iOS share extension, Mac), code map, release history and open items in one file
- `docs/packing_slip_form.md` — Packing Slip form: the two layouts (Combined, and Tabs, the earlier screen) and the per-user choice, moving between cases in place, New case numbering, code map
- `docs/fields_sheet.md` — Fields sheet of a card (POS Upload items, Packing Slip): outline with ticks, drag to reorder and nest, labels; rules, storage, how to add it to another card
- `docs/packing_slip_overviews_analysis.md` — Packed Qty, draft slips and Cases on the POS Upload and Delivery Note forms (Desk and app): join by `dn_detail`, calculation rules kept in step with the Desk scripts, the one slip request, permissions, app code map (7.1), Order Progress stages and the two bars of a line (7.5)
- `docs/document_printing.md` — printing a document (POS Upload first): formats from `getdoctype` `__print_formats` with fallbacks, `has_permission` print check, `download_pdf` parameters and errors, Android/iOS print and share, how to add another DocType
- `docs/crm_module.md` — CRM module (since 2.90.0): screens, rules for visibility, stages, saving and call logs, `crm` server calls, one open form per kind, what was tested, launch steps; scope decisions in `docs/crm_module_brief.md`
- `docs/backup_monitor.md` — Dashboard backup card and backup pushes: Backup Log contract, when a result is not trusted, who sees it; the n8n check and ERP records are in `erp-scripts` `backup-monitor/`
- `docs/batch_age_validation.md` — Oldest stock first: a batch is refused while an older batch of the item has stock (age = earliest Purchase Receipt, `WH-` warehouses under the pick warehouse's parent, drafts netted, no in-app override)
