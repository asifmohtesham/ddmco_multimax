import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/services/attendance_notify_scheduler.dart';
import 'package:multimax/app/data/services/digest_scheduler.dart';
import 'package:multimax/app/data/services/push_service.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/notification_settings/notification_settings_controller.dart';

class _FakeGetStorage {
  final Map<String, dynamic> _data = {};
  Future<void> write(String key, dynamic value) async {
    _data[key] = value;
  }

  Future<void> remove(String key) async {
    _data.remove(key);
  }

  T? read<T>(String key) => _data[key] as T?;
  bool hasData(String key) => _data.containsKey(key);
}

class _FakeWork implements WorkScheduler {
  @override
  Future<void> registerOneOff(
      {required String uniqueName,
      required String taskName,
      required Duration initialDelay}) async {}

  @override
  Future<void> cancel(String uniqueName) async {}
}

/// Same seam, but records what it saw — for asserting AttendanceNotifyScheduler
/// actually re-armed (cancel vs registerOneOff) rather than just counting calls.
class _RecordingWork implements WorkScheduler {
  final List<String> calls = [];

  @override
  Future<void> registerOneOff(
      {required String uniqueName,
      required String taskName,
      required Duration initialDelay}) async {
    calls.add('registerOneOff:$uniqueName');
  }

  @override
  Future<void> cancel(String uniqueName) async {
    calls.add('cancel:$uniqueName');
  }
}

class _CountingScheduler extends DigestScheduler {
  int rearms = 0;
  _CountingScheduler(StorageService storage)
      : super(storage: storage, work: _FakeWork());

  @override
  Future<void> rearm() async => rearms++;
}

class _FakePush extends PushService {
  _FakePush() : super(supported: true);
  final syncs = <bool>[];

  @override
  Future<void> sync({bool askPermission = true}) async => syncs.add(askPermission);
}

void main() {
  const user = 'asif@example.com';
  late _FakeGetStorage box;
  late StorageService storage;
  late _CountingScheduler scheduler;
  bool permissionAnswer = true;
  int permissionAsks = 0;

  NotificationSettingsController build() => NotificationSettingsController(
        storage: storage,
        scheduler: scheduler,
        attendanceScheduler:
            AttendanceNotifyScheduler(storage: storage, work: _FakeWork()),
        isAndroid: false,
        notificationsAllowed: () async => true,
        requestPermission: () async {
          permissionAsks++;
          return permissionAnswer;
        },
      );

  setUp(() {
    box = _FakeGetStorage();
    box._data['currentUser'] = {
      'name': user,
      'full_name': 'Asif',
      'email': user,
    };
    storage = StorageService.withStorage(box as dynamic);
    scheduler = _CountingScheduler(storage);
    permissionAnswer = true;
    permissionAsks = 0;
  });

  tearDown(() => Get.deleteAll(force: true));

  test('loads defaults on init', () {
    final c = build()..onInit();
    expect(c.enabled.value, isFalse);
    expect(c.times, ['09:00']);
    expect(c.days, {1, 2, 3, 4, 5, 6, 7});
    expect(c.doctypeKeys, {
      'purchase_order',
      'sales_order',
      'purchase_receipt',
      'delivery_note',
      'stock_entry',
      'pos_upload',
    });
  });

  test('enable asks permission, persists, re-arms', () async {
    final c = build()..onInit();
    await c.setEnabled(true);
    expect(permissionAsks, 1);
    expect(c.enabled.value, isTrue);
    expect(storage.getDigestEnabled(user), isTrue);
    expect(scheduler.rearms, 1);
  });

  test('permission denied → reverts, does not persist', () async {
    permissionAnswer = false;
    final c = build()..onInit();
    await c.setEnabled(true);
    expect(c.enabled.value, isFalse);
    expect(storage.getDigestEnabled(user), isFalse);
    expect(scheduler.rearms, 0);
  });

  test('disable never asks permission, persists, re-arms', () async {
    final c = build()..onInit();
    await c.setEnabled(true);
    await c.setEnabled(false);
    expect(permissionAsks, 1); // only the enable asked
    expect(storage.getDigestEnabled(user), isFalse);
    expect(scheduler.rearms, 2);
  });

  test('addTime formats, sorts, dedupes and caps at 4', () async {
    final c = build()..onInit();
    await c.addTime(16, 0);
    await c.addTime(8, 5);
    expect(c.times, ['08:05', '09:00', '16:00']);
    await c.addTime(8, 5); // duplicate → ignored
    expect(c.times, ['08:05', '09:00', '16:00']);
    await c.addTime(12, 0); // 4th → ok
    await c.addTime(13, 0); // 5th → rejected
    expect(c.times, ['08:05', '09:00', '12:00', '16:00']);
    expect(storage.getDigestTimes(user), ['08:05', '09:00', '12:00', '16:00']);
    // 3 persisting adds (16:00, 08:05, 12:00); the duplicate and the
    // over-cap add both return before persisting/re-arming.
    expect(scheduler.rearms, 3);
  });

  test('removeTime persists and re-arms', () async {
    final c = build()..onInit();
    await c.removeTime('09:00');
    expect(c.times, isEmpty);
    expect(storage.getDigestTimes(user), isEmpty);
    expect(scheduler.rearms, 1);
  });

  test('toggleDay flips membership and persists sorted', () async {
    final c = build()..onInit();
    await c.toggleDay(7);
    expect(c.days, {1, 2, 3, 4, 5, 6});
    expect(storage.getDigestDays(user), [1, 2, 3, 4, 5, 6]);
    await c.toggleDay(7);
    expect(storage.getDigestDays(user), [1, 2, 3, 4, 5, 6, 7]);
    expect(scheduler.rearms, 2);
  });

  test('toggleDoctype flips membership and persists in registry order',
      () async {
    final c = build()..onInit();
    await c.toggleDoctype('purchase_order');
    expect(c.doctypeKeys.contains('purchase_order'), isFalse);
    expect(storage.getDigestDoctypes(user), [
      'sales_order',
      'purchase_receipt',
      'delivery_note',
      'stock_entry',
      'pos_upload',
    ]);
    expect(scheduler.rearms, 1);
  });

  test('loads alarm style default standard on init', () {
    final c = build()..onInit();
    expect(c.alarmStyle.value, 'standard');
  });

  test('setAlarmStyle persists and re-arms', () async {
    final c = build()..onInit();
    await c.setAlarmStyle('alarm');
    expect(c.alarmStyle.value, 'alarm');
    expect(storage.getDigestAlarmStyle(user), 'alarm');
    expect(scheduler.rearms, greaterThan(0));
  });

  group('attendance toggles rearm the attendance scheduler', () {
    // A linked employee, not a System Manager — so the attendance-reminders
    // toggle alone decides whether AttendanceNotifyScheduler.wants() is true,
    // with no interference from the terminal-alerts toggle.
    const employeeUser = {
      'name': user, 'full_name': 'Asif', 'email': user,
      'employee_id': 'HR-EMP-00001',
      'roles': [
        {'role': 'Employee'}
      ],
    };

    late _RecordingWork work;

    NotificationSettingsController buildAndroid() {
      work = _RecordingWork();
      return NotificationSettingsController(
        storage: storage,
        scheduler: scheduler,
        attendanceScheduler: AttendanceNotifyScheduler(storage: storage, work: work, isAndroid: true),
        isAndroid: true,
        notificationsAllowed: () async => true,
        requestPermission: () async => true,
      );
    }

    test('setAttendanceEnabled persists and rearms: cancel then registerOneOff', () async {
      box._data['currentUser'] = employeeUser;
      final c = buildAndroid()..onInit();

      await c.setAttendanceEnabled(false);
      expect(storage.getAttendanceRemindersEnabled(user), isFalse);
      expect(work.calls, ['cancel:$kAttendanceUniqueName']);

      await c.setAttendanceEnabled(true);
      expect(storage.getAttendanceRemindersEnabled(user), isTrue);
      expect(work.calls, ['cancel:$kAttendanceUniqueName', 'registerOneOff:$kAttendanceUniqueName']);
    });

    test('setTerminalEnabled persists and rearms: cancel then registerOneOff', () async {
      const managerUser = {
        'name': user, 'full_name': 'Asif', 'email': user,
        'roles': [
          {'role': 'System Manager'}
        ],
      };
      box._data['currentUser'] = managerUser;
      final c = buildAndroid()..onInit();

      await c.setTerminalEnabled(false);
      expect(storage.getAttendanceTerminalAlerts(user), isFalse);
      expect(work.calls, ['cancel:$kAttendanceUniqueName']);

      await c.setTerminalEnabled(true);
      expect(storage.getAttendanceTerminalAlerts(user), isTrue);
      expect(work.calls, ['cancel:$kAttendanceUniqueName', 'registerOneOff:$kAttendanceUniqueName']);
    });
  });

  group('POS delivery alerts', () {
    late _FakePush push;
    NotificationSettingsController buildPush({bool isAndroid = true}) =>
        NotificationSettingsController(
          storage: storage,
          scheduler: scheduler,
          attendanceScheduler:
              AttendanceNotifyScheduler(storage: storage, work: _FakeWork()),
          isAndroid: isAndroid,
          push: push,
          notificationsAllowed: () async => true,
          requestPermission: () async {
            permissionAsks++;
            return permissionAnswer;
          },
        );

    setUp(() {
      push = _FakePush();
      box._data['currentUser'] = <String, dynamic>{
        ...box._data['currentUser'] as Map,
        'roles': [
          {'role': 'Delivery Dispatcher'}
        ],
      };
    });

    test('shown to a Delivery Dispatcher on Android, on by default', () {
      final c = buildPush()..onInit();
      expect(c.showPush, isTrue);
      expect(c.pushEnabled.value, isTrue);
    });

    test('shown on iOS too (push supported there)', () {
      expect((buildPush(isAndroid: false)..onInit()).showPush, isTrue);
    });

    test('shown whatever the roles: the server decides who gets what', () {
      box._data['currentUser'] = <String, dynamic>{
        ...box._data['currentUser'] as Map,
        'roles': [
          {'role': 'Stock User'}
        ],
      };
      expect((buildPush()..onInit()).showPush, isTrue);
    });

    test('switching off persists and withdraws without a permission prompt', () async {
      final c = buildPush()..onInit();
      await c.setPushEnabled(false);
      expect(storage.getPushDeliveryAlerts(user), isFalse);
      expect(permissionAsks, 0);
      expect(push.syncs, [false]);
    });

    test('switching on asks permission and re-registers', () async {
      final c = buildPush()..onInit();
      await c.setPushEnabled(false);
      await c.setPushEnabled(true);
      expect(storage.getPushDeliveryAlerts(user), isTrue);
      expect(permissionAsks, 1);
      expect(push.syncs, [false, false]);
    });
  });
}
