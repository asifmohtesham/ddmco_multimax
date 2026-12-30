import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:multimax/app/data/utils/frappe_server_messages.dart';

/// A failure in words for the user: [title] says what failed, [message] why.
class FrappeError {
  const FrappeError(this.title, this.message);

  final String title;
  final String message;

  /// Both, for places that show a single text.
  String get text => '$title\n$message';

  @override
  String toString() => text;
}

/// Reads any caught [error]. [action] is the title when the server gave none,
/// such as 'Save failed'.
///
/// Never show `'$error'` or cut `exception` at a colon: the text holds HTML
/// (`style="font-weight: bold;"`) and colons of its own.
FrappeError readFrappeError(Object error, String action) {
  if (kDebugMode) debugPrint('$action: $error');
  if (error is DioException) {
    final response = error.response;
    if (response == null) return FrappeError(action, _noAnswer(error.type));
    return readFrappeBody(response.data, action, status: response.statusCode);
  }
  return FrappeError(action, _appReason(error) ?? _unknown);
}

/// As [readFrappeError], for an error body already in hand.
FrappeError readFrappeBody(Object? data, String action, {int? status}) {
  final body = data is Map ? data : const {};
  final exception = '${body['exception'] ?? ''}';

  // The text of a server fault is for developers, and messages sent with it
  // may describe work that was rolled back.
  final type = _exceptionClass.firstMatch(exception)?.group(1);
  // Read-only mode is a 503 too, but its message is written for the user.
  final readOnly = (body['exc_type'] ?? type) == 'InReadOnlyMode';
  if (status != null && status >= 500 && !readOnly) {
    return FrappeError(
      action,
      'The server had a problem${type == null ? '' : ' ($type)'}. Try again.',
    );
  }

  final titles = {
    for (final m in serverMessages(body['_server_messages'])) ?m.title,
  };
  final reason = frappeReason(body);
  if (reason != null) {
    return FrappeError(titles.length == 1 ? titles.single : action, reason);
  }
  return FrappeError(action, switch (status) {
    403 => "You don't have permission to do this.",
    404 => 'The server could not find this record.',
    _ => _unknown,
  });
}

/// The server's own words in an error [body], or null when it sent none.
String? frappeReason(Map body) {
  final said = {
    for (final m in serverMessages(body['_server_messages'])) m.text,
  };
  if (said.length > 1) return said.map((text) => '• $text').join('\n');
  if (said.length == 1) return said.single;

  final exception = '${body['exception'] ?? ''}';
  final message = body['message'];
  for (final html in [
    exception.replaceFirst(_exceptionClass, ''),
    if (message is String) message,
  ]) {
    final text = messageHtmlToText(html);
    if (text.isNotEmpty) return text;
  }
  return null;
}

const _unknown = 'Something went wrong. Try again.';

String _noAnswer(DioExceptionType type) => switch (type) {
  DioExceptionType.sendTimeout || DioExceptionType.receiveTimeout =>
    'The server took too long to answer. It may still have done this, '
        'so refresh before you try again.',
  _ => 'Could not reach the server. Check the connection and try again.',
};

/// The reason in an `Exception('…')` the app threw for the user to read.
String? _appReason(Object error) {
  final raw = '$error';
  if (!raw.startsWith('Exception: ') ||
      raw.contains('Traceback (most recent') ||
      raw.contains('DioException')) {
    return null;
  }
  final text = messageHtmlToText(raw.substring('Exception: '.length));
  return text.isEmpty ? null : text;
}

/// `frappe.exceptions.ValidationError: ` or `KeyError: ` at the start of
/// `exception`, but not the `Row 1: ` of a sentence.
final _exceptionClass = RegExp(
  r'^(?:(?:\w+\.)+(?=\w+(?::|$))|(?=\w*(?:Error|Exception)(?::|$)))(\w+)(?::\s*|$)',
);
