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
}
