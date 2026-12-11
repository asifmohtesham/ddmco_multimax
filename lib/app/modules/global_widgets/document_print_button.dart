import 'dart:async';

// Keep the Material import used by the app's supported Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/print_provider.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/document_print_sheet.dart';

/// Header action that prints a saved document through the ERP's print
/// formats. Generic: put it in any form's `extraActions`, for example
/// `DocumentPrintButton(doctype: 'Delivery Note', name: …, isDirty: …)`.
///
/// It asks the server once per document whether the user may print it
/// (Role Permission Manager and User Permissions decide) and hides itself on
/// "no". When the server cannot be asked it stays visible, and the server's
/// own check answers when the PDF is requested. It always occupies one slot
/// (an empty box when hidden), because the form header compares its actions
/// by count.
class DocumentPrintButton extends StatefulWidget {
  const DocumentPrintButton({
    super.key,
    required this.doctype,
    required this.name,
    this.isDirty,
    this.provider,
    this.output,
  });

  final String doctype;

  /// The saved document's name; null or empty while it is new or loading.
  final String? name;

  /// The form's unsaved-changes flag, read when the sheet opens.
  final RxBool? isDirty;

  final PrintProvider? provider;
  final PrintOutput? output;

  @override
  State<DocumentPrintButton> createState() => _DocumentPrintButtonState();
}

class _DocumentPrintButtonState extends State<DocumentPrintButton> {
  final busy = false.obs;

  /// null while the check runs; true also when it could not be made.
  final allowed = Rxn<bool>();
  String? _checkedName;

  PrintProvider get _provider => widget.provider ?? PrintProvider.instance;

  String? get _name {
    final name = widget.name?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(DocumentPrintButton old) {
    super.didUpdateWidget(old);
    if (old.doctype != widget.doctype || old.name != widget.name) _check();
  }

  void _check() {
    final name = _name;
    if (name == _checkedName) return;
    _checkedName = name;
    allowed.value = null;
    if (name == null) return;
    final doctype = widget.doctype;
    unawaited(
      _provider.canPrint(doctype, name).then<bool>(
        (v) => v,
        onError: (_) => true,
      ).then((v) {
        if (mounted && _checkedName == name && widget.doctype == doctype) {
          allowed.value = v;
        }
      }),
    );
  }

  Future<void> _print() async {
    final name = _name;
    if (busy.value || name == null) return;
    busy.value = true;
    try {
      await startDocumentPrint(
        context,
        doctype: widget.doctype,
        name: name,
        isDirty: widget.isDirty?.value ?? false,
        checkPermission: false,
        provider: _provider,
        output: widget.output,
      );
    } finally {
      busy.value = false;
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    // Read the observable first: an Obx must always subscribe to one.
    final isAllowed = allowed.value == true;
    if (_name == null || !isAllowed) {
      return const SizedBox.shrink();
    }
    return AsyncIconButton(
      key: const ValueKey('document-print-button'),
      busy: busy,
      onPressed: _print,
      tooltip: 'Print',
      icon: const Icon(Icons.print_outlined),
    );
  });
}
