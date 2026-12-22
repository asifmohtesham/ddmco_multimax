/// The ERP's Backup Log: one row per backup and day, written by the n8n
/// workflow "Backup Monitor" (see docs/backup_monitor.md).
library;

import 'package:intl/intl.dart';

enum BackupHealth { ok, warning, failed }

/// The check runs daily at 07:00; an older one means the monitor has stopped.
const Duration kBackupCheckMaxAge = Duration(hours: 26);

const List<String> kBackupLogFields = [
  'source',
  'status',
  'details',
  'backup_on',
  'checked_on',
  'total_size',
];

class BackupStatus {
  final String source;
  final String status;
  final String details;
  final DateTime? backupOn;
  final DateTime? checkedOn;
  final double totalSizeMb;

  const BackupStatus({
    required this.source,
    required this.status,
    this.details = '',
    this.backupOn,
    this.checkedOn,
    this.totalSizeMb = 0,
  });

  factory BackupStatus.fromJson(Map<String, dynamic> json) => BackupStatus(
        source: '${json['source'] ?? ''}',
        status: '${json['status'] ?? ''}',
        details: '${json['details'] ?? ''}',
        backupOn: DateTime.tryParse('${json['backup_on'] ?? ''}'),
        checkedOn: DateTime.tryParse('${json['checked_on'] ?? ''}'),
        totalSizeMb: double.tryParse('${json['total_size'] ?? ''}') ?? 0,
      );

  /// A good result that is too old says nothing about last night's backup.
  bool isStale(DateTime now) =>
      checkedOn == null || now.difference(checkedOn!) > kBackupCheckMaxAge;

  BackupHealth health(DateTime now) {
    if (status == 'Failed') return BackupHealth.failed;
    if (status != 'OK' || isStale(now)) return BackupHealth.warning;
    return BackupHealth.ok;
  }

  /// One line under the backup's name.
  String summary(DateTime now) {
    final time = DateFormat('d MMM, HH:mm');
    if (isStale(now)) {
      return checkedOn == null
          ? 'Never checked'
          : 'Not checked since ${time.format(checkedOn!)}';
    }
    if (status != 'OK' && details.isNotEmpty) return details;
    if (backupOn == null) return 'No backup found';
    // A test restore has a result, not a size.
    if (totalSizeMb == 0 && details.isNotEmpty) {
      return '${time.format(backupOn!)} · $details';
    }
    final size = totalSizeMb >= 1024
        ? '${(totalSizeMb / 1024).toStringAsFixed(1)} GB'
        : '${totalSizeMb.toStringAsFixed(0)} MB';
    return '${time.format(backupOn!)} · $size';
  }
}

/// The newest row of each backup, from rows sorted newest first.
List<BackupStatus> latestPerBackup(Iterable<BackupStatus> newestFirst) {
  final seen = <String>{};
  return [
    for (final b in newestFirst)
      if (seen.add(b.source)) b,
  ]..sort((a, b) => a.source.compareTo(b.source));
}

/// The worst state of all backups.
BackupHealth overallBackupHealth(List<BackupStatus> backups, DateTime now) =>
    backups.fold(BackupHealth.ok, (worst, b) {
      final h = b.health(now);
      return h.index > worst.index ? h : worst;
    });
