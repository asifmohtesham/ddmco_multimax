// Keep the shared Flutter Material API until the app migrates to material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/backup_status.dart';

/// Latest state of each ERP backup. Controller-free, so widget tests can pump
/// every state. Only users who can read Backup Log get rows to show.
class DashboardBackupCard extends StatelessWidget {
  const DashboardBackupCard({
    super.key,
    required this.backups,
    required this.now,
  });

  final List<BackupStatus> backups;
  final DateTime now;

  static (IconData, String) _look(BackupHealth h) => switch (h) {
        BackupHealth.ok => (Icons.cloud_done_outlined, 'Backups OK'),
        BackupHealth.warning => (Icons.warning_amber_rounded, 'Check backups'),
        BackupHealth.failed => (Icons.cloud_off_outlined, 'Backup failed'),
      };

  static (Color, Color) _colours(BuildContext context, BackupHealth h) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (h) {
      BackupHealth.ok => (
          AppColors.green500,
          dark ? AppColors.green300 : AppColors.green700
        ),
      BackupHealth.warning => (
          AppColors.orange500,
          dark ? AppColors.orange300 : AppColors.orange700
        ),
      BackupHealth.failed => (
          AppColors.red500,
          dark ? AppColors.red300 : AppColors.red700
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final overall = overallBackupHealth(backups, now);
    final (icon, title) = _look(overall);
    final (base, ink) = _colours(context, overall);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: s.fg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: overall == BackupHealth.ok
              ? s.border
              : base.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: base.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: ink, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: s.text,
                  ),
                ),
              ),
            ],
          ),
          for (final b in backups) _row(context, b),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, BackupStatus b) {
    final s = context.scheme;
    final health = b.health(now);
    final (_, ink) = _colours(context, health);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              health == BackupHealth.ok
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              size: 16,
              color: ink,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.source,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: s.text,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  b.summary(now),
                  style: TextStyle(fontSize: 12, color: s.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
