import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/modules/crm/crm_format.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';

CrmTask _task(String name, String due, {String to = 'me', String s = 'Todo'}) =>
    CrmTask.fromJson({
      'name': name,
      'title': name,
      'status': s,
      'due_date': due,
      'assigned_to': to,
    });

void main() {
  test('every offered time is ahead, and none is offered twice', () {
    for (var hour = 0; hour < 24; hour++) {
      for (var day = 1; day <= 7; day++) {
        for (final retry in [true, false]) {
          final now = DateTime(2026, 12, day, hour, 40);
          final presets = followUpPresets(now, retry: retry);
          expect(presets, isNotEmpty);
          expect(presets.length, lessThanOrEqualTo(4));
          expect(presets.every((p) => p.at.isAfter(now)), isTrue,
              reason: '$now $presets');
          expect(presets.map((p) => p.at).toSet(), hasLength(presets.length));
          expect(
            presets.map((p) => p.label).toSet(),
            hasLength(presets.length),
          );
        }
      }
    }
  });

  test('the due follow-up is my earliest open one, late or for today', () {
    final now = DateTime(2026, 12, 29, 11);
    final tasks = [
      _task('tomorrow', '2026-12-30 09:00:00'),
      _task('today', '2026-12-29 16:00:00'),
      _task('late', '2026-12-20 09:00:00'),
      _task('done', '2026-12-10 09:00:00', s: 'Done'),
      _task('theirs', '2026-12-10 09:00:00', to: 'sara'),
    ];
    expect(dueFollowUp(tasks, 'me', now)?.name, 'late');
    expect(dueFollowUp([tasks.first], 'me', now), isNull);
    expect(openTasks(tasks).map((t) => t.name), isNot(contains('done')));
  });

  test('days are named from today', () {
    final now = DateTime(2026, 12, 29, 11);
    expect(crmDayLabel(DateTime(2026, 12, 29, 1), now), 'Today');
    expect(crmDayLabel(DateTime(2026, 12, 28, 23), now), 'Yesterday');
    expect(
      crmDueLabel(DateTime(2026, 12, 30, 10), now),
      allOf(contains('Tomorrow'), contains('10:00')),
    );
    expect(
      crmDueLabel(DateTime(2026, 12, 30), now, dateOnly: true),
      isNot(contains('00:00')),
    );
  });
}
