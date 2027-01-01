import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';
import 'package:ourhub/features/spiritual_life/domain/prayer_schedule.dart';
import 'package:ourhub/shared/dates.dart';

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

  late Set<int> pending;
  late List<String> days;
  late LocalReminderService service;

  setUp(() async {
    pending = {};
    days = [];
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize' || 'requestNotificationsPermission':
          return true;
        case 'zonedSchedule':
          final arguments = call.arguments as Map;
          pending.add(arguments['id'] as int);
          days.add(arguments['scheduledDateTime'] as String);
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
    service = LocalReminderService();
    await service.init();
  });

  test('loading drops reminders your partner deleted or turned off', () async {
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

  test('the daily question does not come on a day that is answered', () async {
    final now = DateTime.now();
    final today = isoDay(now);
    await service.syncQuestion(wanted: true, answered: true);
    expect(pending, {
      for (var i = 0; i < maxQuestionReminders; i++) questionNotificationId + i
    });
    expect(days.toSet(), hasLength(maxQuestionReminders));
    expect(days.where((day) => day.startsWith(today)), isEmpty);

    days.clear();
    await service.syncQuestion(wanted: true, answered: false);
    expect(days.where((day) => day.startsWith(today)),
        hasLength(now.hour < questionHour ? 1 : 0));

    await service.syncQuestion(wanted: false, answered: false);
    expect(pending, isEmpty);
  });

  test('events that repeat get a reminder each time', () async {
    CalendarEvent event(int id, {EventRepeat? repeat}) => CalendarEvent(
          id: id,
          coupleId: 1,
          title: 'Gym',
          startAt: DateTime.now().add(const Duration(days: 2)),
          reminderLeadMinutes: 60,
          repeat: repeat,
          repeatUntil: DateTime.now().add(const Duration(days: 17)),
        );

    pending.add(prayerNotificationId(1, 0)); // Must stay.
    await service.syncEvents(
        [event(1, repeat: EventRepeat.weekly), event(2)]);
    expect(pending, {
      prayerNotificationId(1, 0),
      for (var i = 0; i < 4; i++) eventNotificationId(i),
    });

    await service.syncEvents([event(2)]);
    expect(pending, {prayerNotificationId(1, 0), eventNotificationId(0)});
  });
}
