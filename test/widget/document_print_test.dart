import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/print_format_option.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/global_widgets/document_print_button.dart';
import 'package:multimax/app/modules/global_widgets/document_print_sheet.dart';
import 'package:multimax/app/modules/global_widgets/link_field_widget.dart';

import '../helpers/print_fakes.dart';

class _FakeBox {
  final Map<String, dynamic> _m = {};
  T? read<T>(String key) => _m[key] as T?;
  Future<void> write(String key, dynamic value) async => _m[key] = value;
  Future<void> remove(String key) async => _m.remove(key);
}

DioException _status(int code, Map body) => DioException(
  requestOptions: RequestOptions(path: ''),
  response: Response(
    requestOptions: RequestOptions(path: ''),
    statusCode: code,
    data: utf8.encode(jsonEncode(body)),
  ),
);

void main() {
  late FakePrintProvider provider;
  late FakePrintOutput output;
  late StorageService storage;

  setUp(() {
    Get.testMode = true;
    provider = FakePrintProvider();
    output = FakePrintOutput();
    storage = StorageService.withStorage(_FakeBox());
  });
  tearDown(Get.reset);

  Future<void> openSheet(
    WidgetTester tester, {
    bool isDirty = false,
    PrintFormatList formats = fakeFormats,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => DocumentPrintSheet(
                  doctype: 'POS Upload',
                  name: 'PU-1',
                  formats: formats,
                  isDirty: isDirty,
                  provider: provider,
                  output: output,
                  storage: storage,
                  user: 'u@x',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  final link = find.byKey(const ValueKey('print-format-link'));

  /// What the Print Format link field shows.
  String selected(WidgetTester tester) => tester
      .widget<LinkFieldWidget>(link)
      .controller
      .text;

  group('DocumentPrintSheet', () {
    testWidgets('lists the formats with the default preselected and the '
        'letterhead off, then prints and closes', (tester) async {
      await openSheet(tester);

      expect(find.text('Print POS Upload PU-1'), findsOneWidget);
      expect(selected(tester), 'Order Form (Default)');
      expect(find.byType(RadioListTile<String>), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(
        tester.widget<SwitchListTile>(find.byKey(const ValueKey('print-letterhead'))).value,
        isFalse,
      );

      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();

      expect(provider.pdfRequests, [('POS Upload', 'PU-1', 'Order Form', false)]);
      expect(output.printed, ['PU-1 - Order Form']);
      expect(find.byType(DocumentPrintSheet), findsNothing);
      final prefs = storage.getPrintPrefs('POS Upload', 'u@x');
      expect(prefs.format, 'Order Form');
      expect(prefs.letterhead, isFalse);
    });

    testWidgets('a single format is still a link field', (tester) async {
      await openSheet(
        tester,
        formats: const PrintFormatList([PrintFormatOption('Standard')]),
      );
      expect(link, findsOneWidget);
      expect(selected(tester), 'Standard');
      expect(find.byType(RadioListTile<String>), findsNothing);

      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('print-format-Standard')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('print-format-Standard')));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentPrintSheet), findsOneWidget);
      expect(selected(tester), 'Standard');
    });

    testWidgets('many formats use the same link field and the chosen one is '
        'printed', (tester) async {
      final many = PrintFormatList([
        const PrintFormatOption('Order Form', isDefault: true),
        for (final n in ['B', 'C', 'D', 'E']) PrintFormatOption(n),
        const PrintFormatOption('Standard'),
      ]);
      await openSheet(tester, formats: many);

      expect(link, findsOneWidget);
      expect(selected(tester), 'Order Form (Default)');

      await tester.tap(link);
      await tester.pumpAndSettle();
      for (final n in ['Order Form', 'B', 'C', 'D', 'E', 'Standard']) {
        expect(find.byKey(ValueKey('print-format-$n')), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('print-format-D')));
      await tester.pumpAndSettle();
      expect(selected(tester), 'D');

      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();
      expect(provider.pdfRequests.single, ('POS Upload', 'PU-1', 'D', false));
      expect(storage.getPrintPrefs('POS Upload', 'u@x').format, 'D');
    });

    testWidgets('the remembered choice wins and Standard with letterhead is '
        'sent', (tester) async {
      await storage.savePrintPrefs(
        'POS Upload',
        'u@x',
        format: 'Standard',
        letterhead: true,
      );
      await openSheet(tester);
      expect(selected(tester), 'Standard');

      await tester.tap(find.text('Share PDF'));
      await tester.pumpAndSettle();
      expect(provider.pdfRequests.single, ('POS Upload', 'PU-1', 'Standard', true));
      expect(output.shared, ['PU-1 - Standard.pdf']);
    });

    testWidgets('a cancelled print keeps the sheet open and reuses the PDF '
        'for Share', (tester) async {
      output.printResult = false;
      await openSheet(tester);
      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentPrintSheet), findsOneWidget);

      await tester.tap(find.text('Share PDF'));
      await tester.pumpAndSettle();
      expect(provider.pdfRequests, hasLength(1));
      expect(output.shared, hasLength(1));
    });

    testWidgets('shows a spinner on the pressed button and ignores taps while '
        'busy', (tester) async {
      provider.pdfGate = Completer<void>();
      await openSheet(tester);
      await tester.tap(find.text('Print'));
      await tester.pump();

      expect(find.text('Preparing…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // Visible on the disabled (grey) button, not white-on-grey.
      final context = tester.element(find.byType(DocumentPrintSheet));
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .color,
        Theme.of(context).colorScheme.onSurface,
      );
      await tester.tap(find.text('Share PDF'), warnIfMissed: false);
      await tester.pump();
      expect(provider.pdfRequests, hasLength(1));

      provider.pdfGate!.complete();
      await tester.pumpAndSettle();
      expect(output.printed, hasLength(1));
      expect(output.shared, isEmpty);
    });

    testWidgets('unsaved changes disable both actions with a note', (
      tester,
    ) async {
      await openSheet(tester, isDirty: true);
      expect(find.textContaining('Save your changes first'), findsOneWidget);
      final print = tester.widget<FilledButton>(
        find.ancestor(of: find.text('Print'), matching: find.byWidgetPredicate((w) => w is FilledButton)),
      );
      expect(print.onPressed, isNull);
      final share = tester.widget<OutlinedButton>(
        find.ancestor(of: find.text('Share PDF'), matching: find.byWidgetPredicate((w) => w is OutlinedButton)),
      );
      expect(share.onPressed, isNull);
    });

    testWidgets('an error is shown and the sheet stays open', (tester) async {
      provider.pdfError = _status(403, {'exc_type': 'PermissionError'});
      await openSheet(tester);
      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();

      expect(
        find.text("You don't have permission to print POS Upload PU-1."),
        findsOneWidget,
      );
      expect(find.byType(DocumentPrintSheet), findsOneWidget);
      expect(output.printed, isEmpty);
    });

    testWidgets('a format that no longer exists refreshes the list', (
      tester,
    ) async {
      provider.pdfError = _status(404, {'exc_type': 'DoesNotExistError'});
      provider.formats = const PrintFormatList([PrintFormatOption('Standard')]);
      await openSheet(tester);
      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();

      expect(find.textContaining('"Order Form" no longer exists'), findsOneWidget);
      expect(provider.invalidations, 1);
      expect(selected(tester), 'Standard');
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('print-format-Order Form')), findsNothing);
      expect(find.byKey(const ValueKey('print-format-Standard')), findsOneWidget);
    });

    testWidgets('a device without a print dialog offers Share only', (
      tester,
    ) async {
      output.deviceCanPrint = false;
      await openSheet(tester);
      expect(find.text('Print'), findsNothing);
      expect(find.text('Share PDF'), findsOneWidget);
    });

    testWidgets('the partial note and muted inks in dark mode', (tester) async {
      await openSheet(
        tester,
        formats: PrintFormatList.standardOnly,
        theme: ThemeData(brightness: Brightness.dark),
      );
      final note = tester.widget<Text>(find.text('Other formats could not be loaded.'));
      expect(note.style?.color, AppScheme.of(Brightness.dark).textMuted);
    });
  });

  group('DocumentPrintButton', () {
    Future<void> pumpButton(WidgetTester tester, {String? name = 'PU-1'}) async {
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                DocumentPrintButton(
                  doctype: 'POS Upload',
                  name: name,
                  isDirty: false.obs,
                  provider: provider,
                  output: output,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder button() => find.byKey(const ValueKey('document-print-button'));

    testWidgets('shown when the server allows printing', (tester) async {
      await pumpButton(tester);
      expect(button(), findsOneWidget);
      expect(provider.permissionChecks, ['PU-1']);
    });

    testWidgets('hidden when the server says no', (tester) async {
      provider.canPrintResult = false;
      await pumpButton(tester);
      expect(button(), findsNothing);
    });

    testWidgets('shown when the server cannot be asked', (tester) async {
      provider.canPrintResult = _status(502, const {});
      await pumpButton(tester);
      expect(button(), findsOneWidget);
    });

    testWidgets('hidden for an unsaved document, without asking', (tester) async {
      await pumpButton(tester, name: null);
      expect(button(), findsNothing);
      expect(provider.permissionChecks, isEmpty);
    });

    testWidgets('spins while the formats load, ignores a second tap, then '
        'opens the sheet', (tester) async {
      provider.formatGate = Completer<void>();
      await pumpButton(tester);
      await tester.tap(button());
      await tester.pump();

      final spinner = find.descendant(
        of: button(),
        matching: find.byType(CircularProgressIndicator),
      );
      expect(spinner, findsOneWidget);
      await tester.tap(button(), warnIfMissed: false);
      await tester.pump();

      provider.formatGate!.complete();
      await tester.pumpAndSettle();
      expect(provider.formatFetches, 1);
      expect(find.byType(DocumentPrintSheet), findsOneWidget);
      // The button already checked the permission; it is not asked again.
      expect(provider.permissionChecks, ['PU-1']);
    });
  });
}
