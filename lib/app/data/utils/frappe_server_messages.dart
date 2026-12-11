import 'dart:convert';

import 'package:multimax/app/core/utils/html_text.dart';

/// The text of Frappe's `_server_messages`: API v1 sends a JSON array of
/// JSON-encoded message objects. Returns `null` when there is none.
String? serverMessageText(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  try {
    final outer = jsonDecode(raw);
    if (outer is! List) return null;
    final texts = <String>[];
    for (final entry in outer) {
      final decoded = entry is String ? jsonDecode(entry) : entry;
      final message = decoded is Map ? decoded['message'] : null;
      if (message is! String) continue;
      final text = htmlToSingleLine(message);
      if (text.isNotEmpty) texts.add(text);
    }
    return texts.isEmpty ? null : texts.join('\n');
  } on FormatException {
    return null;
  }
}
