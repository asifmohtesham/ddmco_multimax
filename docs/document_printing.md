# Printing documents

The app prints a document by asking the ERP to render one of its print
formats to PDF, then hands the PDF to the device's print dialog or share
sheet. Nothing about the layout lives in the app: a format added, disabled or
made the default in Desk shows up without a release.

POS Upload is the first DocType wired up. The pieces are generic; see
[Adding printing to another DocType](#adding-printing-to-another-doctype).

## Where users print

- **Form:** the Print icon in the header (`DocumentPrintButton`), next to the
  realtime sync icon. It appears only for a saved document the user may print.
- **List:** long-press a row. The row's arrow turns into a spinner while the
  app checks the permission and loads the formats, then the print sheet opens.
  A tap still opens the form.

The print sheet has a **Print Format** link field (`LinkFieldWidget`) showing
the chosen format; a tap opens the list of formats (the DocType default
first, marked "(Default)"). It is a link field however many formats there
are, one included. Below it are a **Letterhead** switch (off by default) and
two actions:
**Print** (the system print dialog, which shows its own page preview) and
**Share PDF**. The last format and letterhead choice is remembered per user
and DocType. With unsaved changes on the form, both actions are disabled:
the PDF is made from the saved document.

## Who may print

The **Role Permission Manager** decides. A user may print a document when one
of their roles has **Print** ticked for the DocType, subject to User
Permissions and "If Owner". The app does not keep a role list and has no
System Manager shortcut. It asks the server for each document:

`GET /api/method/frappe.client.has_permission`
`doctype=<DocType>&docname=<name>&perm_type=print`

`download_pdf` runs the same check on the server, so the button and the PDF
cannot disagree. The answer lives only as long as the open form or the
long-pressed row, so a change in the Role Permission Manager applies the next
time a form is opened. When the check cannot be made (offline, server error),
the Print icon stays visible and the server's answer to the PDF request
decides.

Print Settings still apply on the server: `allow_print_for_draft` and
`allow_print_for_cancelled`. When the server refuses, its own message is shown.

## Which formats are offered

`PrintProvider.fetchPrintFormats(doctype)`, in this order:

1. `frappe.desk.form.load.getdoctype` (`doctype`, `with_parent=1`), the call
   Desk makes to open a form. Ordinary users may make it on v15 and v16. The
   DocType entry in `docs[]` carries `__print_formats` (the enabled Print
   Format rows for the DocType) and `default_print_format`, with Property
   Setters applied.
2. If `__print_formats` is missing: `frappe.client.get_list` on Print Format
   with `fields=["name","print_format_type","raw_printing","disabled"]`,
   `filters=[["doc_type","=",<DocType>],["disabled","=",0]]`,
   `order_by=name asc`, `limit_page_length=0`. The default still comes from
   the getdoctype answer when there was one.
3. If neither can be read (for example Print Format is not readable for the
   user): **Standard** alone, with the note "Other formats could not be
   loaded." A Standard-only answer is not cached, so the next attempt asks
   again.

The list is built the way Desk's `frappe.meta.get_print_formats` builds it:
disabled, raw-printing and `JS` formats are dropped (they make no PDF), the
rest are sorted by name, **Standard** is added, and the DocType default (when
it is offered) moves to the top. The preselected format is the user's last
choice when it is still offered, else the default, else the first.

The list is cached per user and DocType for 5 minutes, so long-pressing many
rows costs one request. A "format no longer exists" answer drops the cache and
reloads the list in the open sheet.

## The PDF

`GET /api/method/frappe.utils.print_format.download_pdf`

| parameter | value |
|---|---|
| `doctype` | the DocType |
| `name` | the document name |
| `format` | the chosen format (`Standard` included) |
| `no_letterhead` | `1` with the switch off, `0` with it on |

- It is a GET, so the v16 CSRF check does not apply. The arguments are the
  same on v15 and v16. `letterhead` and `language` are not sent, so the
  server's defaults apply.
- `receiveTimeout` is 120 seconds: Chrome rendering of a long format can take
  more than the client's 20-second default.
- The body must contain `%PDF-` in its first kilobyte. A 200 that is not a PDF
  (an HTML login or proxy page) is reported as a server failure.
- Within one opening of the sheet the PDF is kept per format and letterhead,
  so Print followed by Share downloads once.

### Errors

`readablePrintError` (`lib/app/data/utils/print_error.dart`) decodes the error
body (a bytes request receives it as bytes) and maps it:

| server answer | message |
|---|---|
| 403 / `PermissionError` | You don't have permission to print `<DocType> <name>`. |
| 404 / `DoesNotExistError` | The print format "X" no longer exists. Pick another. |
| 417 / `ValidationError` | The server's own message (`_server_messages`) |
| ≥ 500, or a non-PDF body | The server could not make the PDF. Try again, or pick another format. |
| no connection | Could not reach the server. Check the connection and try again. |
| timeout | The server took too long to make the PDF. Try again. |

Errors show as a snackbar; the sheet stays open to retry or pick another
format.

## On the device

- **Print:** `Printing.layoutPdf` from the `printing` package. On Android
  (phones and the warehouse handhelds) this is the Android print framework:
  any installed print service (Mopria, vendor plugins), and always "Save as
  PDF". On iOS it is AirPrint. When `Printing.info().canPrint` is false the
  Print action is hidden and Share stays.
- **Share PDF:** `share_plus`, the file named `<name> - <format>.pdf`, with a
  share origin for the iPad popover.
- No Android permission or iOS plist key is needed. The iOS release on the Mac
  needs `pod install` after the package was added.

## Code

| piece | file |
|---|---|
| Format list, permission check, PDF download | `lib/app/data/providers/print_provider.dart` |
| Format model | `lib/app/data/models/print_format_option.dart` |
| Error messages | `lib/app/data/utils/print_error.dart` |
| Bytes GET of a whitelisted method | `ApiProvider.getMethodBytes` |
| Remembered choice | `StorageService.getPrintPrefs` / `savePrintPrefs` |
| Sheet, `startDocumentPrint`, `PrintOutput` | `lib/app/modules/global_widgets/document_print_sheet.dart` |
| Header button | `lib/app/modules/global_widgets/document_print_button.dart` |
| POS Upload form / list wiring | `pos_upload_form_screen.dart`, `pos_upload_screen.dart`, `pos_upload_controller.dart` |

Tests: `test/unit/print_provider_test.dart`, `test/unit/print_error_test.dart`,
`test/widget/document_print_test.dart`, `test/widget/pos_upload_list_print_test.dart`,
and the print cases in `test/widget/pos_upload_form_screen_test.dart`. Fakes
live in `test/helpers/print_fakes.dart`.

## Adding printing to another DocType

- **Form:** add to the header's `extraActions`, in its own `Obx`:

  ```dart
  Obx(() => DocumentPrintButton(
    doctype: 'Delivery Note',
    name: controller.deliveryNote.value?.name,
    isDirty: controller.isDirty,
  )),
  ```

  The button always takes one slot (an empty box when hidden), because the
  header compares its actions by count.
- **List:** call `startDocumentPrint(context, doctype: …, name: …)` from the
  row's `onLongPress`, with a busy name in the controller as POS Upload does.
- Tick **Print** for the right roles in the Role Permission Manager.

## Checked and not checked

Unit and widget tests cover the format rules, the fallbacks, the request
parameters, the errors, the sheet, the button and the list long-press.
Not yet checked against a server: that v16 (16.56 / 16.60) returns
`__print_formats` in getdoctype for an ordinary user, and the end-to-end print
on a device as an ordinary user. If `__print_formats` is missing, the
get_list and Standard-only fallbacks apply.
