import 'dart:convert';

import 'package:multimax/app/core/utils/html_text.dart';

/// One entry of `_server_messages`. [title] is null when Frappe sent only its
/// generic one.
typedef ServerMessage = ({String? title, String text});

/// Frappe's `_server_messages`: API v1 sends a JSON array of JSON-encoded
/// message objects. Empty when there is none.
List<ServerMessage> serverMessages(Object? raw) {
  if (raw is! String || raw.isEmpty) return const [];
  try {
    final outer = jsonDecode(raw);
    if (outer is! List) return const [];
    final result = <ServerMessage>[];
    for (final entry in outer) {
      final decoded = entry is String ? jsonDecode(entry) : entry;
      if (decoded is! Map) continue;
      final message = decoded['message'];
      if (message is! String) continue;
      final text = messageHtmlToText(message);
      if (text.isEmpty) continue;
      final title = htmlToSingleLine('${decoded['title'] ?? ''}');
      final generic = const {'', 'message', 'error'}.contains(
        title.toLowerCase(),
      );
      result.add((title: generic ? null : title, text: text));
    }
    return result;
  } on FormatException {
    return const [];
  }
}

/// The text of [serverMessages], one per line, or `null` when there is none.
String? serverMessageText(Object? raw) {
  final messages = serverMessages(raw);
  return messages.isEmpty ? null : messages.map((m) => m.text).join('\n');
}

/// The HTML of a Frappe message as text to read: blocks, list items and table
/// rows each start a line, list items get a bullet.
String messageHtmlToText(String html) {
  var s = html;
  // As in a browser, line breaks in the source of markup are only spaces.
  if (_tag.hasMatch(s)) s = s.replaceAll(RegExp(r'\s+'), ' ');
  s = s
      .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), '&nbsp;&nbsp;')
      .replaceAll(
        RegExp(
          r'</?(?:p|div|ul|ol|table|tr|h[1-6]|hr)\b[^>]*>',
          caseSensitive: false,
        ),
        '\n',
      );
  return htmlToPlainText(s)
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && line != '•')
      .join('\n');
}

final _tag = RegExp(r'</?[a-z][^>]*>', caseSensitive: false);
