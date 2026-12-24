import 'package:multimax/app/data/models/crm_json.dart';

/// A `CRM Lead Status` or `CRM Deal Status`. Its [type] decides how the app
/// treats it; the name is free text that Desk can change.
class CrmStatus {
  const CrmStatus({
    required this.name,
    this.color = '',
    this.type = '',
    this.position = 0,
  });

  factory CrmStatus.fromJson(Map<String, dynamic> json) => CrmStatus(
    name: crmText(json['name']),
    color: crmText(json['color']),
    type: crmText(json['type']),
    position: crmDouble(json['position']).toInt(),
  );

  final String name;
  final String color;

  /// Open, Ongoing, On Hold, Won or Lost.
  final String type;
  final int position;

  bool get isLost => type == 'Lost';
  bool get isClosed => isLost || type == 'Won';
}
