import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/backup_status.dart';
import 'package:multimax/app/modules/home/widgets/dashboard_backup_card.dart';
import 'package:multimax/main.dart' show buildAppTheme;

void main() {
  final now = DateTime(2026, 12, 22, 9);
  BackupStatus b(String source, String status, [String details = '']) =>
      BackupStatus(
        source: source,
        status: status,
        details: details,
        backupOn: DateTime(2026, 12, 22),
        checkedOn: DateTime(2026, 12, 22, 7),
        totalSizeMb: 1291.9,
      );

  double contrast(Color a, Color b) {
    final l = [a.computeLuminance(), b.computeLuminance()]..sort();
    return (l[1] + 0.05) / (l[0] + 0.05);
  }

  for (final brightness in Brightness.values) {
    for (final (status, title) in [
      ('OK', 'Backups OK'),
      ('Unknown', 'Check backups'),
      ('Failed', 'Backup failed'),
    ]) {
      testWidgets('$status in ${brightness.name}, narrow phone, large text',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(AppScheme.of(brightness), brightness),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: DashboardBackupCard(now: now, backups: [
                  b('ERP Google Drive', status,
                      'No complete backup since 21 Dec 00:00 (31 hours ago). '
                      'The backup of 22 Dec 00:00 is missing: private files.'),
                  b('Server', 'OK'),
                ]),
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
        expect(find.text(title), findsOneWidget);
        expect(find.text('Server'), findsOneWidget);

        final card = find.byType(DashboardBackupCard);
        final surface = AppScheme.of(brightness).fg;
        for (final t in tester.widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)))) {
          expect(contrast(t.style!.color!, surface), greaterThan(4.5),
              reason: t.data);
        }
      });
    }
  }
}
