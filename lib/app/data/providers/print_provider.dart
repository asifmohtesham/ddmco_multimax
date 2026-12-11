import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:get/get.dart';
import 'package:multimax/app/data/models/print_format_option.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/global_search_service.dart';
import 'package:multimax/app/data/utils/print_error.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';

/// Prints any DocType through the ERP's print formats, using only standard
/// Frappe methods that an ordinary user may call on v15 and v16
/// (docs/document_printing.md):
///
/// - the formats come from `frappe.desk.form.load.getdoctype`
///   (`__print_formats`, `default_print_format`), with
///   `frappe.client.get_list` on Print Format as a fallback;
/// - whether the user may print a document comes from
///   `frappe.client.has_permission` with `perm_type=print`, which follows
///   the Role Permission Manager and User Permissions;
/// - the PDF comes from `frappe.utils.print_format.download_pdf`.
class PrintProvider {
  PrintProvider({
    ApiProvider? api,
    String? Function()? currentUser,
    DateTime Function()? now,
  }) : _apiOverride = api,
       _currentUser = currentUser ?? _signedInUser,
       _now = now ?? DateTime.now;

  /// The app-wide instance, created on first use and kept for the session,
  /// so the format cache is shared by every screen that prints.
  static PrintProvider get instance => Get.isRegistered<PrintProvider>()
      ? Get.find<PrintProvider>()
      : Get.put(PrintProvider(), permanent: true);

  static const downloadPdfMethod = 'frappe.utils.print_format.download_pdf';
  static const pdfTimeout = Duration(seconds: 120);

  /// How long a DocType's format list is reused, so long-pressing many list
  /// rows costs one request while a change in Desk still shows up soon.
  static const formatCacheLifetime = Duration(minutes: 5);

  final ApiProvider? _apiOverride;
  final String? Function() _currentUser;
  final DateTime Function() _now;
  final _formatCache = <String, ({DateTime at, PrintFormatList list})>{};
  final _formatFetches = <String, Future<PrintFormatList>>{};

  ApiProvider get _api => _apiOverride ?? Get.find<ApiProvider>();

  static String? _signedInUser() {
    if (!Get.isRegistered<AuthenticationController>()) return null;
    return Get.find<AuthenticationController>().currentUser.value?.email;
  }

  String _cacheKey(String doctype) => '${_currentUser() ?? ''}::$doctype';

  /// The print formats offered for [doctype]. Never throws: when nothing can
  /// be read it offers "Standard" alone ([PrintFormatList.partial]).
  Future<PrintFormatList> fetchPrintFormats(String doctype) {
    final key = _cacheKey(doctype);
    final cached = _formatCache[key];
    if (cached != null &&
        _now().difference(cached.at) < formatCacheLifetime) {
      return Future.value(cached.list);
    }
    return _formatFetches.putIfAbsent(key, () async {
      try {
        final list = await _loadPrintFormats(doctype);
        // A Standard-only answer is not kept, so the next tap tries again.
        if (!list.partial) {
          _formatCache[key] = (at: _now(), list: list);
        }
        return list;
      } finally {
        _formatFetches.remove(key);
      }
    });
  }

  /// Forgets [doctype]'s formats, for example after the server said the
  /// chosen format no longer exists.
  void invalidateFormats(String doctype) =>
      _formatCache.remove(_cacheKey(doctype));

  Future<PrintFormatList> _loadPrintFormats(String doctype) async {
    String? defaultFormat;
    try {
      final response = await _api.getDocTypeMeta(doctype);
      final fromMeta = printFormatsFromMeta(response.data, doctype);
      if (fromMeta != null) return fromMeta;
      defaultFormat = defaultPrintFormatFromMeta(response.data, doctype);
    } catch (e) {
      if (kDebugMode) debugPrint('Print formats: getdoctype failed: $e');
    }
    try {
      final response = await _api.callMethod(
        'frappe.client.get_list',
        params: printFormatListParams(doctype),
      );
      final list = printFormatsFromList(
        response.data,
        defaultFormat: defaultFormat,
      );
      if (list != null) return list;
    } catch (e) {
      // A 403 here means the user may not read Print Format.
      if (kDebugMode) debugPrint('Print formats: get_list failed: $e');
    }
    return PrintFormatList.standardOnly;
  }

  /// Query for the Print Format list fallback.
  static Map<String, dynamic> printFormatListParams(String doctype) => {
    'doctype': 'Print Format',
    'fields': jsonEncode([
      'name',
      'print_format_type',
      'raw_printing',
      'disabled',
    ]),
    'filters': jsonEncode([
      ['doc_type', '=', doctype],
      ['disabled', '=', 0],
    ]),
    'order_by': 'name asc',
    'limit_page_length': 0,
  };

  /// The formats in a `getdoctype` response, or `null` when the response
  /// has no `__print_formats` list (then the caller falls back). Pure.
  static PrintFormatList? printFormatsFromMeta(dynamic data, String doctype) {
    final meta = GlobalSearchService.extractDocTypeMeta(data, doctype);
    final rows = meta?['__print_formats'];
    if (rows is! List) return null;
    return buildPrintFormats(
      rows,
      defaultFormat: defaultPrintFormatFromMeta(data, doctype),
    );
  }

  /// The DocType's `default_print_format` from a `getdoctype` response.
  static String? defaultPrintFormatFromMeta(dynamic data, String doctype) {
    final value = GlobalSearchService.extractDocTypeMeta(
      data,
      doctype,
    )?['default_print_format'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  /// The formats in a `frappe.client.get_list` response on Print Format, or
  /// `null` when the response is not a list. Pure.
  static PrintFormatList? printFormatsFromList(
    dynamic data, {
    String? defaultFormat,
  }) {
    final rows = data is Map ? data['message'] : null;
    if (rows is! List) return null;
    return buildPrintFormats(rows, defaultFormat: defaultFormat);
  }

  /// Builds the list the way Desk's `frappe.meta.get_print_formats` does:
  /// drops disabled, JS and raw-printing formats (they make no PDF), sorts by
  /// name, adds "Standard", and moves the DocType default to the top. Pure.
  static PrintFormatList buildPrintFormats(
    List rows, {
    String? defaultFormat,
  }) {
    final names = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final name = row['name'];
      if (name is! String || name.trim().isEmpty) continue;
      if (_truthy(row['disabled']) || _truthy(row['raw_printing'])) continue;
      if (row['print_format_type'] == 'JS') continue;
      names.add(name.trim());
    }
    final ordered = names.where((n) => n != PrintFormatList.standard).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    ordered.add(PrintFormatList.standard);

    final validDefault = defaultFormat != null && ordered.contains(defaultFormat)
        ? defaultFormat
        : null;
    if (validDefault != null && validDefault != PrintFormatList.standard) {
      ordered
        ..remove(validDefault)
        ..insert(0, validDefault);
    }
    return PrintFormatList([
      for (final n in ordered)
        PrintFormatOption(n, isDefault: n == validDefault),
    ]);
  }

  static bool _truthy(Object? value) =>
      value == 1 || value == true || value == '1';

  /// Whether the signed-in user may print [doctype] [name], as the server
  /// decides it from the Role Permission Manager and User Permissions.
  /// Throws on a network or server error, so the caller can tell "no" from
  /// "could not ask".
  Future<bool> canPrint(String doctype, String name) async {
    final response = await _api.hasDocPermission(doctype, name, 'print');
    return ApiProvider.parseHasDocPermissionResponse(response.data);
  }

  /// Query parameters for `download_pdf`.
  static Map<String, dynamic> downloadPdfParams({
    required String doctype,
    required String name,
    required String format,
    required bool letterhead,
  }) => {
    'doctype': doctype,
    'name': name,
    'format': format,
    'no_letterhead': letterhead ? 0 : 1,
  };

  /// The PDF of [doctype] [name] in [format]. Throws [DioException] on an
  /// HTTP or network error and [NotAPdfException] when the server answers
  /// with something that is not a PDF.
  Future<Uint8List> downloadPdf({
    required String doctype,
    required String name,
    required String format,
    required bool letterhead,
  }) async {
    final bytes = await _api.getMethodBytes(
      downloadPdfMethod,
      params: downloadPdfParams(
        doctype: doctype,
        name: name,
        format: format,
        letterhead: letterhead,
      ),
      receiveTimeout: pdfTimeout,
    );
    if (!looksLikePdf(bytes)) throw const NotAPdfException();
    return bytes;
  }

  /// Whether [bytes] hold a PDF: the `%PDF-` header within the first
  /// kilobyte, as PDF readers accept. Pure.
  static bool looksLikePdf(List<int> bytes) {
    const magic = [0x25, 0x50, 0x44, 0x46, 0x2D]; // %PDF-
    final end = bytes.length < 1024 ? bytes.length : 1024;
    for (var i = 0; i + magic.length <= end; i++) {
      var match = true;
      for (var j = 0; j < magic.length; j++) {
        if (bytes[i + j] != magic[j]) {
          match = false;
          break;
        }
      }
      if (match) return true;
    }
    return false;
  }
}
