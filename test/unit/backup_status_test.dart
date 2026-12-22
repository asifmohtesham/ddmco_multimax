import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/backup_status.dart';

void main() {
  final now = DateTime(2026, 12, 22, 9);
  BackupStatus row(Map<String, dynamic> over) => BackupStatus.fromJson({
        'source': 'Server',
        'status': 'OK',
        'details': 'All parts present.',
        'backup_on': '2026-12-22 00:00:03',
        'checked_on': '2026-12-22 07:00:05.120000',
        'total_size': 1291.9,
        ...over,
      });

  test('a fresh OK row is healthy and shows time and size', () {
    expect(row({}).health(now), BackupHealth.ok);
    expect(row({}).summary(now), '22 Dec, 00:00 · 1.3 GB');
    expect(row({'total_size': 88.4}).summary(now), endsWith('88 MB'));
  });

  test('problems show their details', () {
    final failed = row({'status': 'Failed', 'details': 'No complete backup.'});
    expect(failed.health(now), BackupHealth.failed);
    expect(failed.summary(now), 'No complete backup.');
    expect(row({'status': 'Warning'}).health(now), BackupHealth.warning);
    expect(row({'status': 'Unknown'}).health(now), BackupHealth.warning);
  });

  test('an old OK row is not trusted: the monitor has stopped', () {
    final old = row({'checked_on': '2026-12-20 07:00:00'});
    expect(old.health(now), BackupHealth.warning);
    expect(old.summary(now), 'Not checked since 20 Dec, 07:00');
    expect(row({'checked_on': null}).summary(now), 'Never checked');
  });

  test('an unexpected status or missing values never read as OK', () {
    final empty = BackupStatus.fromJson(const {});
    expect(empty.health(now), BackupHealth.warning);
    expect(row({'status': 'New state'}).health(now), BackupHealth.warning);
  });

  test('keeps the newest row per backup; the worst decides overall', () {
    final latest = latestPerBackup([
      row({}),
      row({'source': 'ERP Google Drive', 'status': 'Failed'}),
      row({'status': 'Failed'}),
    ]);
    expect(latest.map((b) => (b.source, b.status)),
        [('ERP Google Drive', 'Failed'), ('Server', 'OK')]);
    expect(overallBackupHealth(latest, now), BackupHealth.failed);
    expect(overallBackupHealth(const [], now), BackupHealth.ok);
  });

  test('a test restore shows its result, not 0 MB', () {
    final restore = BackupStatus.fromJson({
      'source': 'Test Restore',
      'status': 'OK',
      'details': 'Restored and matched live in 2 min.',
      'backup_on': '2026-12-23 01:05:25',
      'checked_on': '2026-12-23 01:11:00',
      'total_size': 0,
    });
    expect(restore.summary(DateTime(2026, 12, 23, 9)),
        '23 Dec, 01:05 · Restored and matched live in 2 min.');
  });
}
