import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:multimax/app/data/models/print_format_option.dart';
import 'package:multimax/app/data/providers/print_provider.dart';
import 'package:multimax/app/modules/global_widgets/document_print_sheet.dart';

final fakePdf = Uint8List.fromList(utf8.encode('%PDF-1.7 test'));

const fakeFormats = PrintFormatList([
  PrintFormatOption('Order Form', isDefault: true),
  PrintFormatOption('Standard'),
]);

class FakePrintProvider extends PrintProvider {
  FakePrintProvider() : super(currentUser: () => 'u@x');

  Object? canPrintResult = true; // bool or an error to throw
  Completer<bool>? canPrintGate;
  PrintFormatList formats = fakeFormats;
  Completer<void>? formatGate;
  Completer<void>? pdfGate;
  Object? pdfError;
  int formatFetches = 0;
  int invalidations = 0;
  final pdfRequests = <(String, String, String, bool)>[];
  final permissionChecks = <String>[];

  @override
  Future<bool> canPrint(String doctype, String name) async {
    permissionChecks.add(name);
    if (canPrintGate != null) return canPrintGate!.future;
    final result = canPrintResult;
    if (result is bool) return result;
    throw result!;
  }

  @override
  Future<PrintFormatList> fetchPrintFormats(String doctype) async {
    formatFetches++;
    await formatGate?.future;
    return formats;
  }

  @override
  void invalidateFormats(String doctype) => invalidations++;

  @override
  Future<Uint8List> downloadPdf({
    required String doctype,
    required String name,
    required String format,
    required bool letterhead,
  }) async {
    pdfRequests.add((doctype, name, format, letterhead));
    await pdfGate?.future;
    if (pdfError != null) throw pdfError!;
    return fakePdf;
  }
}

class FakePrintOutput extends PrintOutput {
  bool deviceCanPrint = true;
  bool printResult = true;
  bool shareResult = true;
  final printed = <String>[];
  final shared = <String>[];

  @override
  Future<bool> canPrint() async => deviceCanPrint;

  @override
  Future<bool> printPdf(Uint8List bytes, {required String jobName}) async {
    printed.add(jobName);
    return printResult;
  }

  @override
  Future<bool> sharePdf(
    Uint8List bytes, {
    required String fileName,
    Rect? origin,
  }) async {
    shared.add(fileName);
    return shareResult;
  }
}
