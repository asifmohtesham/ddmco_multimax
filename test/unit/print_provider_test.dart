import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/print_format_option.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/print_provider.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/data/utils/print_error.dart';

Map<String, dynamic> _meta({
  Object? printFormats = const [],
  String? defaultFormat,
  String doctype = 'POS Upload',
}) => {
  'docs': [
    {
      'doctype': 'DocType',
      'name': doctype,
      'default_print_format': ?defaultFormat,
      '__print_formats': ?printFormats,
    },
  ],
};

Map<String, dynamic> _row(
  String name, {
  int disabled = 0,
  int raw = 0,
  String type = 'Jinja',
}) => {
  'name': name,
  'disabled': disabled,
  'raw_printing': raw,
  'print_format_type': type,
};

Response _ok(Object data) =>
    Response(requestOptions: RequestOptions(path: ''), statusCode: 200, data: data);

DioException _status(int code, [Object? data]) => DioException(
  requestOptions: RequestOptions(path: ''),
  response: Response(
    requestOptions: RequestOptions(path: ''),
    statusCode: code,
    data: data,
  ),
);

class _FakeApi extends Fake implements ApiProvider {
  Object? metaData;
  Object? metaError;
  Object? listData;
  Object? listError;
  Object? permissionData;
  Object? permissionError;
  Uint8List pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.7\n...'));
  int metaCalls = 0;
  int listCalls = 0;
  final methodCalls = <(String, Map<String, dynamic>?, Duration?)>[];
  final permissionCalls = <(String, String, String)>[];

  @override
  Future<Response> getDocTypeMeta(String doctype) async {
    metaCalls++;
    if (metaError != null) throw metaError!;
    return _ok(metaData ?? const {});
  }

  @override
  Future<Response> callMethod(String method, {Map<String, dynamic>? params}) async {
    listCalls++;
    expect(method, 'frappe.client.get_list');
    if (listError != null) throw listError!;
    return _ok(listData ?? const {});
  }

  @override
  Future<Response> hasDocPermission(
    String doctype,
    String name,
    String ptype,
  ) async {
    permissionCalls.add((doctype, name, ptype));
    if (permissionError != null) throw permissionError!;
    return _ok(permissionData ?? const {});
  }

  @override
  Future<Uint8List> getMethodBytes(
    String method, {
    Map<String, dynamic>? params,
    Duration? receiveTimeout,
  }) async {
    methodCalls.add((method, params, receiveTimeout));
    return pdfBytes;
  }
}

void main() {
  group('buildPrintFormats', () {
    test('adds Standard after the formats, sorted by name', () {
      final list = PrintProvider.buildPrintFormats([
        _row('Order Form'),
        _row('Delivery Copy'),
      ]);
      expect(list.names, ['Delivery Copy', 'Order Form', 'Standard']);
      expect(list.defaultName, isNull);
      expect(list.partial, isFalse);
    });

    test('moves the default to the top and marks it', () {
      final list = PrintProvider.buildPrintFormats([
        _row('Delivery Copy'),
        _row('Order Form'),
      ], defaultFormat: 'Order Form');
      expect(list.names, ['Order Form', 'Delivery Copy', 'Standard']);
      expect(list.options.first, const PrintFormatOption('Order Form', isDefault: true));
      expect(list.defaultName, 'Order Form');
    });

    test('drops disabled, raw-printing and JS formats', () {
      final list = PrintProvider.buildPrintFormats([
        _row('Order Form'),
        _row('Old', disabled: 1),
        _row('Label', raw: 1),
        _row('Client', type: 'JS'),
        'not a row',
        {'name': ''},
      ]);
      expect(list.names, ['Order Form', 'Standard']);
    });

    test('a default that is not offered is ignored', () {
      final list = PrintProvider.buildPrintFormats([
        _row('Order Form'),
      ], defaultFormat: 'Gone');
      expect(list.names, ['Order Form', 'Standard']);
      expect(list.defaultName, isNull);
    });

    test('Standard as the default stays last but is marked', () {
      final list = PrintProvider.buildPrintFormats([
        _row('Order Form'),
        _row('Standard'),
      ], defaultFormat: 'Standard');
      expect(list.names, ['Order Form', 'Standard']);
      expect(list.defaultName, 'Standard');
    });
  });

  group('printFormatsFromMeta', () {
    test('reads __print_formats and default_print_format', () {
      final list = PrintProvider.printFormatsFromMeta(
        _meta(printFormats: [_row('Order Form')], defaultFormat: 'Order Form'),
        'POS Upload',
      )!;
      expect(list.names, ['Order Form', 'Standard']);
      expect(list.defaultName, 'Order Form');
    });

    test('accepts the message-wrapped shape', () {
      final list = PrintProvider.printFormatsFromMeta({
        'message': _meta(printFormats: [_row('Order Form')]),
      }, 'POS Upload');
      expect(list!.names, ['Order Form', 'Standard']);
    });

    test('is null when the key is missing, so the caller falls back', () {
      expect(
        PrintProvider.printFormatsFromMeta(_meta(printFormats: null), 'POS Upload'),
        isNull,
      );
      expect(PrintProvider.printFormatsFromMeta('junk', 'POS Upload'), isNull);
    });
  });

  test('printFormatsFromList parses a get_list answer', () {
    final list = PrintProvider.printFormatsFromList({
      'message': [_row('Order Form'), _row('Label', raw: 1)],
    }, defaultFormat: 'Order Form');
    expect(list!.names, ['Order Form', 'Standard']);
    expect(list.defaultName, 'Order Form');
    expect(PrintProvider.printFormatsFromList({'message': 'x'}), isNull);
  });

  test('the get_list fallback asks for enabled formats of the DocType', () {
    final params = PrintProvider.printFormatListParams('POS Upload');
    expect(params['doctype'], 'Print Format');
    expect(jsonDecode(params['filters'] as String), [
      ['doc_type', '=', 'POS Upload'],
      ['disabled', '=', 0],
    ]);
    expect(params['limit_page_length'], 0);
  });

  group('fetchPrintFormats', () {
    late _FakeApi api;
    late DateTime now;
    late PrintProvider provider;

    setUp(() {
      api = _FakeApi();
      now = DateTime(2026, 12, 11, 9);
      provider = PrintProvider(api: api, currentUser: () => 'u@x', now: () => now);
    });

    test('uses getdoctype when it carries the formats', () async {
      api.metaData = _meta(printFormats: [_row('Order Form')]);
      final list = await provider.fetchPrintFormats('POS Upload');
      expect(list.names, ['Order Form', 'Standard']);
      expect(api.listCalls, 0);
    });

    test('falls back to get_list, keeping the meta default', () async {
      api.metaData = _meta(printFormats: null, defaultFormat: 'Order Form');
      api.listData = {
        'message': [_row('Delivery Copy'), _row('Order Form')],
      };
      final list = await provider.fetchPrintFormats('POS Upload');
      expect(list.names, ['Order Form', 'Delivery Copy', 'Standard']);
      expect(list.partial, isFalse);
    });

    test('offers Standard alone when Print Format cannot be read', () async {
      api.metaError = _status(500);
      api.listError = _status(403, {'exc_type': 'PermissionError'});
      final list = await provider.fetchPrintFormats('POS Upload');
      expect(list.names, ['Standard']);
      expect(list.partial, isTrue);
    });

    test('caches for five minutes per user, and invalidate forgets', () async {
      api.metaData = _meta(printFormats: [_row('Order Form')]);
      await provider.fetchPrintFormats('POS Upload');
      await provider.fetchPrintFormats('POS Upload');
      expect(api.metaCalls, 1);

      now = now.add(PrintProvider.formatCacheLifetime);
      await provider.fetchPrintFormats('POS Upload');
      expect(api.metaCalls, 2);

      provider.invalidateFormats('POS Upload');
      await provider.fetchPrintFormats('POS Upload');
      expect(api.metaCalls, 3);
    });

    test('a Standard-only answer is not cached', () async {
      api.metaError = _status(500);
      api.listError = _status(403);
      await provider.fetchPrintFormats('POS Upload');
      await provider.fetchPrintFormats('POS Upload');
      expect(api.metaCalls, 2);
    });
  });

  group('canPrint', () {
    test('asks has_permission with perm_type print for the document', () async {
      final api = _FakeApi()
        ..permissionData = {
          'message': {'has_permission': true},
        };
      final provider = PrintProvider(api: api, currentUser: () => 'u@x');
      expect(await provider.canPrint('POS Upload', 'PU-1'), isTrue);
      expect(api.permissionCalls, [('POS Upload', 'PU-1', 'print')]);

      api.permissionData = {
        'message': {'has_permission': false},
      };
      expect(await provider.canPrint('POS Upload', 'PU-1'), isFalse);
    });

    test('throws when the server cannot be asked', () async {
      final api = _FakeApi()..permissionError = _status(502);
      final provider = PrintProvider(api: api, currentUser: () => 'u@x');
      expect(provider.canPrint('POS Upload', 'PU-1'), throwsA(isA<DioException>()));
    });
  });

  group('downloadPdf', () {
    test('sends exactly the download_pdf parameters with a long timeout', () async {
      final api = _FakeApi();
      final provider = PrintProvider(api: api, currentUser: () => 'u@x');
      final bytes = await provider.downloadPdf(
        doctype: 'POS Upload',
        name: 'PU-1',
        format: 'Order Form',
        letterhead: false,
      );
      expect(bytes, api.pdfBytes);
      final (method, params, timeout) = api.methodCalls.single;
      expect(method, 'frappe.utils.print_format.download_pdf');
      expect(params, {
        'doctype': 'POS Upload',
        'name': 'PU-1',
        'format': 'Order Form',
        'no_letterhead': 1,
      });
      expect(timeout, const Duration(seconds: 120));

      await provider.downloadPdf(
        doctype: 'POS Upload',
        name: 'PU-1',
        format: 'Standard',
        letterhead: true,
      );
      expect(api.methodCalls.last.$2!['no_letterhead'], 0);
    });

    test('rejects a body that is not a PDF', () async {
      final api = _FakeApi()
        ..pdfBytes = Uint8List.fromList(utf8.encode('<html>Login</html>'));
      final provider = PrintProvider(api: api, currentUser: () => 'u@x');
      expect(
        provider.downloadPdf(
          doctype: 'POS Upload',
          name: 'PU-1',
          format: 'Standard',
          letterhead: false,
        ),
        throwsA(isA<NotAPdfException>()),
      );
    });

    test('looksLikePdf accepts a header after leading bytes', () {
      expect(PrintProvider.looksLikePdf(utf8.encode('%PDF-1.4')), isTrue);
      expect(PrintProvider.looksLikePdf(utf8.encode('\n\n%PDF-1.4')), isTrue);
      expect(PrintProvider.looksLikePdf(utf8.encode('%PD')), isFalse);
      expect(PrintProvider.looksLikePdf(const []), isFalse);
    });
  });

  group('print prefs', () {
    test('default to no format and letterhead off, and round-trip', () async {
      final storage = StorageService.withStorage(_FakeBox());
      final initial = storage.getPrintPrefs('POS Upload', 'u@x');
      expect(initial.format, isNull);
      expect(initial.letterhead, isFalse);

      await storage.savePrintPrefs(
        'POS Upload',
        'u@x',
        format: 'Order Form',
        letterhead: true,
      );
      final saved = storage.getPrintPrefs('POS Upload', 'u@x');
      expect(saved.format, 'Order Form');
      expect(saved.letterhead, isTrue);
      expect(storage.getPrintPrefs('POS Upload', 'other@x').format, isNull);
    });
  });

  test('initialSelection prefers the remembered, then default, then first', () {
    const list = PrintFormatList([
      PrintFormatOption('Order Form', isDefault: true),
      PrintFormatOption('Standard'),
    ]);
    expect(list.initialSelection('Standard'), 'Standard');
    expect(list.initialSelection('Gone'), 'Order Form');
    expect(list.initialSelection(null), 'Order Form');
    expect(
      const PrintFormatList([PrintFormatOption('Standard')]).initialSelection(null),
      'Standard',
    );
  });
}

class _FakeBox {
  final Map<String, dynamic> _m = {};
  T? read<T>(String key) => _m[key] as T?;
  Future<void> write(String key, dynamic value) async => _m[key] = value;
  Future<void> remove(String key) async => _m.remove(key);
}
