import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:multimax/app/core/utils/html_text.dart';
import 'package:multimax/app/data/utils/frappe_server_messages.dart';

/// The server answered 200 to `download_pdf` but the body is not a PDF
/// (an HTML login or proxy page, for example).
class NotAPdfException implements Exception {
  const NotAPdfException();

  @override
  String toString() => 'NotAPdfException: the response is not a PDF';
}

/// What went wrong when printing, so callers can react (refresh the format
/// list when the format is gone) as well as show [message].
enum PrintFailure { permission, formatMissing, validation, server, offline, timeout, other }

/// A readable print failure.
class PrintError {
  const PrintError(this.kind, this.message);

  final PrintFailure kind;
  final String message;

  @override
  String toString() => 'PrintError($kind, $message)';
}

/// Turns a failed print-format or `download_pdf` request into a sentence for
/// the user. [doctype] and [name] name the document; [format] the print
/// format that was asked for.
PrintError readablePrintError(
  Object error, {
  required String doctype,
  required String name,
  String? format,
}) {
  if (kDebugMode) debugPrint('Printing $doctype $name failed: $error');

  const serverFailure =
      'The server could not make the PDF. Try again, or pick another format.';
  if (error is NotAPdfException) {
    return const PrintError(PrintFailure.server, serverFailure);
  }
  if (error is! DioException) {
    return const PrintError(
      PrintFailure.other,
      'Could not print. Try again.',
    );
  }

  final status = error.response?.statusCode;
  final body = decodeErrorBody(error.response?.data);
  final rawException = body['exception'];
  final exception = rawException is String ? rawException : '';
  final exceptionClass = _exceptionClass.firstMatch(exception)?.group(1);
  final type = body['exc_type'] ?? exceptionClass;

  if (status == 403 || type == 'PermissionError') {
    return PrintError(
      PrintFailure.permission,
      "You don't have permission to print $doctype $name.",
    );
  }
  if (status == 404 || type == 'DoesNotExistError') {
    return PrintError(
      PrintFailure.formatMissing,
      format == null
          ? 'The server could not find $doctype $name or its print format.'
          : 'The print format "$format" no longer exists. Pick another.',
    );
  }
  if (status == 417 || type == 'ValidationError') {
    final message = serverMessageText(body['_server_messages']) ??
        _exceptionText(exceptionClass, exception);
    if (message != null) return PrintError(PrintFailure.validation, message);
  }
  if (status != null && status >= 500) {
    return const PrintError(PrintFailure.server, serverFailure);
  }

  return switch (error.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout => const PrintError(
      PrintFailure.offline,
      'Could not reach the server. Check the connection and try again.',
    ),
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => const PrintError(
      PrintFailure.timeout,
      'The server took too long to make the PDF. Try again.',
    ),
    _ => status == null
        ? const PrintError(
            PrintFailure.offline,
            'Could not reach the server. Check the connection and try again.',
          )
        : const PrintError(PrintFailure.server, serverFailure),
  };
}

/// The JSON object in an error body, which a bytes request receives as a
/// list of UTF-8 bytes. Anything that is not a JSON object gives `{}`.
Map decodeErrorBody(Object? data) {
  if (data is Map) return data;
  String? text;
  if (data is List<int>) {
    text = utf8.decode(data, allowMalformed: true);
  } else if (data is String) {
    text = data;
  }
  if (text == null || text.isEmpty) return const {};
  try {
    final decoded = jsonDecode(text);
    return decoded is Map ? decoded : const {};
  } on FormatException {
    return const {};
  }
}

String? _exceptionText(String? exceptionClass, String exception) {
  if (exceptionClass != 'ValidationError') return null;
  final separator = exception.indexOf(':');
  if (separator == -1) return null;
  final text = htmlToSingleLine(exception.substring(separator + 1));
  return text.isEmpty ? null : text;
}

final _exceptionClass = RegExp(r'^(?:\w+\.)*(\w+)(?=:|$)');
