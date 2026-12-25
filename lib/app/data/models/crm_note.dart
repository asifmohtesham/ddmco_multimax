import 'package:multimax/app/core/utils/html_text.dart';
import 'package:multimax/app/data/models/crm_json.dart';

/// A Frappe CRM `FCRM Note`.
class CrmNote {
  const CrmNote({
    required this.name,
    this.title = '',
    this.content = '',
    this.owner = '',
    this.modified = '',
  });

  factory CrmNote.fromJson(Map<String, dynamic> json) => CrmNote(
    name: crmText(json['name']),
    title: crmText(json['title']),
    content: crmText(json['content']),
    owner: crmText(json['owner']),
    modified: crmText(json['modified']),
  );

  final String name;
  final String title;

  /// HTML.
  final String content;
  final String owner;
  final String modified;

  String get plainText => htmlToPlainText(content);

  /// The title and the text below it. A note saved without a title is named
  /// after its first line, which would otherwise show twice.
  (String heading, String body) get shown {
    final text = plainText;
    final lines = text.split('\n');
    final first = lines.first.trim();
    final named =
        first == title || (title.length > 40 && first.startsWith(title));
    return named ? (first, lines.skip(1).join('\n').trim()) : (title, text);
  }
}
