import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/spiritual_life/domain/prayer_schedule.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');

  PrayerSchedule schedule(int id, {required bool reminder}) => PrayerSchedule(
        id: id,
        coupleId: 1,
        createdBy: 1,
        title: 'Morning',
        weekdays: const [0, 4],
        time: '08:00',
        graceMinutes: 60,
        reminderEnabled: reminder,
      );

  test('loading drops reminders your partner deleted or turned off', () async {
    final pending = <int>{};
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize' || 'requestNotificationsPermission':
          return true;
        case 'zonedSchedule':
          pending.add((call.arguments as Map)['id'] as int);
        case 'cancel':
          pending.remove((call.arguments as Map)['id'] as int);
        case 'pendingNotificationRequests':
          return [
            for (final id in pending)
              {'id': id, 'title': '', 'body': '', 'payload': ''}
          ];
      }
      return null;
    });
    final service = LocalReminderService();
    await service.init();

    await service.syncPrayerSchedules([
      schedule(1, reminder: true),
      schedule(2, reminder: true),
      schedule(3, reminder: true),
    ]);
    expect(pending, hasLength(6));

    pending.add(5); // A goal's reminder, which must stay.
    await service.syncPrayerSchedules([
      schedule(1, reminder: true),
      schedule(2, reminder: false),
    ]);
    expect(pending,
        {5, prayerNotificationId(1, 0), prayerNotificationId(1, 4)});
  });
}
