import 'dart:async';

import 'package:flutter/foundation.dart';
// Keep the Material import used by the app's supported Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/print_format_option.dart';
import 'package:multimax/app/data/providers/print_provider.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/data/utils/print_error.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

/// Where a printed PDF goes on the device. Replaced in tests.
abstract class PrintOutput {
  const PrintOutput();

  /// Whether the device has a print dialog at all.
  Future<bool> canPrint();

  /// Opens the system print dialog (Android print framework, iOS AirPrint).
  /// True when the job was sent, false when the user cancelled.
  Future<bool> printPdf(Uint8List bytes, {required String jobName});

  /// Opens the share sheet. True when the user shared or saved the file.
  Future<bool> sharePdf(
    Uint8List bytes, {
    required String fileName,
    Rect? origin,
  });
}

class DevicePrintOutput extends PrintOutput {
  const DevicePrintOutput();

  @override
  Future<bool> canPrint() async {
    if (kIsWeb) return false;
    try {
      return (await Printing.info()).canPrint;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> printPdf(Uint8List bytes, {required String jobName}) =>
      Printing.layoutPdf(onLayout: (_) => bytes, name: jobName);

  @override
  Future<bool> sharePdf(
    Uint8List bytes, {
    required String fileName,
    Rect? origin,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: fileName, mimeType: 'application/pdf')],
        fileNameOverrides: [fileName],
        sharePositionOrigin: origin,
      ),
    );
    if (result.status == ShareResultStatus.unavailable) {
      throw StateError('File sharing is unavailable');
    }
    return result.status == ShareResultStatus.success;
  }
}

PrintOutput _defaultOutput() => Get.isRegistered<PrintOutput>()
    ? Get.find<PrintOutput>()
    : const DevicePrintOutput();

/// Starts printing [doctype] [name] from anywhere (a form header, a list
/// row): checks the print permission when [checkPermission] is set, loads the
/// formats, then opens [DocumentPrintSheet]. Completes once the sheet is
/// open, or once the user has been told why it cannot open, so callers can
/// clear their busy indicator.
Future<void> startDocumentPrint(
  BuildContext context, {
  required String doctype,
  required String name,
  bool isDirty = false,
  bool checkPermission = true,
  PrintProvider? provider,
  PrintOutput? output,
}) async {
  final printer = provider ?? PrintProvider.instance;
  final results = await Future.wait<Object?>([
    if (checkPermission)
      printer.canPrint(doctype, name).then<bool?>(
        (v) => v,
        // Could not ask: let the server decide when the PDF is requested.
        onError: (_) => null,
      )
    else
      Future<bool?>.value(true),
    printer.fetchPrintFormats(doctype),
  ]);
  if (results[0] == false) {
    GlobalSnackbar.error(
      message: "You don't have permission to print $doctype $name.",
    );
    return;
  }
  if (!context.mounted) return;
  unawaited(
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DocumentPrintSheet(
        doctype: doctype,
        name: name,
        formats: results[1]! as PrintFormatList,
        isDirty: isDirty,
        provider: printer,
        output: output,
      ),
    ),
  );
}

/// Picks a print format and letterhead, then prints or shares the PDF the
/// server renders. Generic: it works for any DocType.
class DocumentPrintSheet extends StatefulWidget {
  /// Up to this many formats show as radio buttons (one tap, all visible);
  /// more show as a dropdown so a long list doesn't push the actions away.
  static const maxRadioFormats = 5;

  const DocumentPrintSheet({
    super.key,
    required this.doctype,
    required this.name,
    required this.formats,
    this.isDirty = false,
    this.provider,
    this.output,
    this.storage,
    this.user,
  });

  final String doctype;
  final String name;
  final PrintFormatList formats;

  /// The form has unsaved changes: the PDF would not show them.
  final bool isDirty;

  final PrintProvider? provider;
  final PrintOutput? output;

  /// Test seams for the remembered choice; default to the app's.
  final StorageService? storage;
  final String? user;

  @override
  State<DocumentPrintSheet> createState() => _DocumentPrintSheetState();
}

enum _Action { print, share }

class _DocumentPrintSheetState extends State<DocumentPrintSheet> {
  final busy = false.obs;
  _Action? _running;
  late PrintFormatList _formats = widget.formats;
  late String _format;
  late bool _letterhead;
  bool _deviceCanPrint = true;
  final _pdfs = <String, Uint8List>{};
  final _shareKey = GlobalKey();

  PrintProvider get _provider => widget.provider ?? PrintProvider.instance;
  PrintOutput get _output => widget.output ?? _defaultOutput();

  StorageService? get _storage =>
      widget.storage ??
      (Get.isRegistered<StorageService>() ? Get.find<StorageService>() : null);

  String? get _user {
    if (widget.user != null) return widget.user;
    if (!Get.isRegistered<AuthenticationController>()) return null;
    return Get.find<AuthenticationController>().currentUser.value?.email;
  }

  @override
  void initState() {
    super.initState();
    final user = _user;
    final prefs = user == null
        ? null
        : _storage?.getPrintPrefs(widget.doctype, user);
    _format = _formats.initialSelection(prefs?.format);
    _letterhead = prefs?.letterhead ?? false;
    unawaited(_checkDevice());
  }

  Future<void> _checkDevice() async {
    final can = await _output.canPrint();
    if (mounted && can != _deviceCanPrint) {
      setState(() => _deviceCanPrint = can);
    }
  }

  String get _fileName {
    final raw = '${widget.name} - $_format';
    final safe = raw.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_').trim();
    return '${safe.isEmpty ? 'document' : safe}.pdf';
  }

  Future<Uint8List> _pdf() async {
    final key = '$_format|$_letterhead';
    final cached = _pdfs[key];
    if (cached != null) return cached;
    final bytes = await _provider.downloadPdf(
      doctype: widget.doctype,
      name: widget.name,
      format: _format,
      letterhead: _letterhead,
    );
    return _pdfs[key] = bytes;
  }

  Future<void> _run(_Action action) async {
    if (busy.value) return;
    busy.value = true;
    setState(() => _running = action);
    final format = _format;
    try {
      final bytes = await _pdf();
      final user = _user;
      if (user != null) {
        unawaited(
          _storage?.savePrintPrefs(
            widget.doctype,
            user,
            format: format,
            letterhead: _letterhead,
          ),
        );
      }
      if (!mounted) return;
      final done = switch (action) {
        _Action.print => await _output.printPdf(
          bytes,
          jobName: _fileName.substring(0, _fileName.length - 4),
        ),
        _Action.share => await _output.sharePdf(
          bytes,
          fileName: _fileName,
          origin: _shareOrigin(),
        ),
      };
      if (done && mounted) Navigator.of(context).pop();
    } catch (e) {
      final error = readablePrintError(
        e,
        doctype: widget.doctype,
        name: widget.name,
        format: format,
      );
      GlobalSnackbar.error(message: error.message);
      if (error.kind == PrintFailure.formatMissing) {
        _provider.invalidateFormats(widget.doctype);
        final fresh = await _provider.fetchPrintFormats(widget.doctype);
        if (mounted) {
          setState(() {
            _formats = fresh;
            _format = fresh.initialSelection(_format);
          });
        }
      }
    } finally {
      busy.value = false;
      if (mounted) setState(() => _running = null);
    }
  }

  Rect? _shareOrigin() {
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    return box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    final disabled = widget.isDirty;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Print ${widget.doctype} ${widget.name}',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Print format',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.textMuted,
                ),
              ),
              if (_formats.options.length > DocumentPrintSheet.maxRadioFormats)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  // Keyed on the list so a refetch (a format deleted while
                  // the sheet was open) resets the field to the new choice.
                  child: KeyedSubtree(
                    key: ValueKey(_formats.names.join('|')),
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('print-format-dropdown'),
                      initialValue: _format,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final option in _formats.options)
                          DropdownMenuItem(
                            value: option.name,
                            child: Text(
                              option.isDefault
                                  ? '${option.name} (Default)'
                                  : option.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null || busy.value) return;
                        setState(() => _format = value);
                      },
                    ),
                  ),
                )
              else
              Flexible(
                child: SingleChildScrollView(
                  child: RadioGroup<String>(
                    groupValue: _format,
                    onChanged: (value) {
                      if (value == null || busy.value) return;
                      setState(() => _format = value);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final option in _formats.options)
                          RadioListTile<String>(
                            key: ValueKey('print-format-${option.name}'),
                            value: option.name,
                            contentPadding: EdgeInsets.zero,
                            minTileHeight: 48,
                            title: Text(option.name),
                            subtitle: option.isDefault
                                ? Text(
                                    'Default',
                                    style: TextStyle(color: scheme.textMuted),
                                  )
                                : null,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_formats.partial)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'Other formats could not be loaded.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.textMuted,
                    ),
                  ),
                ),
              SwitchListTile(
                key: const ValueKey('print-letterhead'),
                title: const Text('Letterhead'),
                value: _letterhead,
                contentPadding: EdgeInsets.zero,
                onChanged: (value) {
                  if (busy.value) return;
                  setState(() => _letterhead = value);
                },
              ),
              if (disabled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Save your changes first — the PDF is made from the '
                    'saved document.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.textMuted,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_deviceCanPrint) ...[
                    Expanded(
                      child: disabled
                          ? FilledButton.icon(
                              onPressed: null,
                              icon: const Icon(Icons.print_outlined),
                              label: const Text('Print'),
                            )
                          : AsyncFilledButton(
                              key: const ValueKey('print-action-print'),
                              busy: busy,
                              showSpinnerWhenBusy: () =>
                                  _running == _Action.print,
                              onPressed: () => _run(_Action.print),
                              icon: const Icon(Icons.print_outlined),
                              label: 'Print',
                              loadingLabel: 'Preparing…',
                            ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Obx(() {
                      final isBusy = busy.value;
                      final spinning = isBusy && _running == _Action.share;
                      return OutlinedButton.icon(
                        key: _shareKey,
                        onPressed: disabled || isBusy
                            ? null
                            : () => _run(_Action.share),
                        icon: spinning
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: theme.colorScheme.primary,
                                ),
                              )
                            : const Icon(Icons.share_outlined),
                        label: Text(spinning ? 'Preparing…' : 'Share PDF'),
                      );
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
