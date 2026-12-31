import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../features/calendar/domain/calendar_event.dart';
import '../../features/goals/domain/goal.dart';
import '../../features/spiritual_life/domain/prayer_schedule.dart';
import '../../features/spiritual_life/domain/reading_plan.dart';

/// First occurrence of a repeating reminder at [hour]:[minute], on or after
/// [now]. Weekly reminders fire on Mondays; monthly ones keep the anchor
/// day-of-month (clamped to shorter months).
DateTime nextOccurrence(ReminderCadence cadence, int hour, int minute, DateTime now) {
  DateTime candidate = DateTime(now.year, now.month, now.day, hour, minute);
  if (candidate.isAfter(now)) return candidate;

  switch (cadence) {
    case ReminderCadence.daily:
      return candidate.add(const Duration(days: 1));
    case ReminderCadence.weekly:
      final daysUntilMonday = (DateTime.monday - candidate.weekday) % 7;
      var next = candidate.add(Duration(days: daysUntilMonday == 0 ? 7 : daysUntilMonday));
      if (!next.isAfter(now)) {
        next = next.add(const Duration(days: 7));
      }
      return next;
    case ReminderCadence.monthly:
      var month = candidate.month + 1;
      var year = candidate.year;
      if (month > 12) {
        month = 1;
        year += 1;
      }
      final day = candidate.day.clamp(1, _daysInMonth(year, month));
      return DateTime(year, month, day, hour, minute);
  }
}

int _daysInMonth(int year, int month) {
  final firstNext = month == 12 ? DateTime(year + 1, 1, 1) : DateTime(year, month + 1, 1);
  return firstNext.subtract(const Duration(days: 1)).day;
}

class LocalReminderService {
  LocalReminderService({this.supported = !kIsWeb});

  /// False in browsers, which cannot schedule notifications. Every call is
  /// then a no-op, and the UI hides its reminder controls.
  final bool supported;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channelId = 'goal_reminders';
  static const _channelName = 'Goal reminders';
  static const _eventChannelId = 'event_reminders';
  static const _eventChannelName = 'Event reminders';

  /// Goal and event ids share the notification id space; offset events so a
  /// goal and an event never cancel each other's notifications.
  int _eventNotificationId(int eventId) => 1000000 + eventId;

  Future<void> init() async {
    if (!supported || _initialized) return;

    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(_deviceTimeZone()));
    } catch (_) {
      // Fall back to UTC default if the device zone is unknown.
    }

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (_) {},
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  String _deviceTimeZone() {
    final offset = DateTime.now().timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs().toString().padLeft(2, '0');
    final minutes = (offset.inMinutes % 60).abs().toString().padLeft(2, '0');
    return 'Etc/GMT$sign$hours:$minutes';
  }

  /// (Re)schedules the repeating notification for [goal]. No-op when the goal
  /// has no reminder configured.
  Future<void> scheduleForGoal(Goal goal) async {
    if (!supported) return;
    await cancelForGoal(goal.id);
    if (!goal.hasReminder) return;

    final hour = goal.reminderHour ?? 9;
    final minute = goal.reminderMinute ?? 0;
    final localNext = nextOccurrence(goal.reminderCadence!, hour, minute, DateTime.now());
    final scheduledDate = tz.TZDateTime.from(localNext, tz.local);

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Reminders for your goals',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    final matcher = switch (goal.reminderCadence!) {
      ReminderCadence.daily => DateTimeComponents.time,
      ReminderCadence.weekly => DateTimeComponents.dayOfWeekAndTime,
      ReminderCadence.monthly => DateTimeComponents.dayOfMonthAndTime,
    };

    await _plugin.zonedSchedule(
      id: goal.id,
      title: goal.title,
      body: 'Reminder: ${goal.title}',
      scheduledDate: scheduledDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: matcher,
    );
  }

  Future<void> cancelForGoal(int goalId) async {
    if (!supported) return;
    await _plugin.cancel(id: goalId);
  }

  /// Schedules the one-shot reminder for [event] (start minus lead time).
  /// No-op when the event has no reminder or the fire time already passed.
  Future<void> scheduleForEvent(CalendarEvent event) async {
    if (!supported) return;
    await cancelForEvent(event.id);
    final fireAtLocal = event.reminderFireAt?.toLocal();
    if (fireAtLocal == null) return;
    if (!fireAtLocal.isAfter(DateTime.now())) return;

    final scheduledDate = tz.TZDateTime.from(fireAtLocal, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _eventChannelId,
        _eventChannelName,
        channelDescription: 'Reminders for your upcoming events',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    await _plugin.zonedSchedule(
      id: _eventNotificationId(event.id),
      title: event.title,
      body: event.location == null || event.location!.isEmpty
          ? 'Coming up: ${event.title}'
          : '${event.title} • ${event.location}',
      scheduledDate: scheduledDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancelForEvent(int eventId) async {
    if (!supported) return;
    await _plugin.cancel(id: _eventNotificationId(eventId));
  }

  // Prayer + reading share offset ranges so they never collide with goals
  // (base ids) or calendar events (1000000+).
  int _prayerNotificationId(int id) => 2000000 + id;
  int _readingNotificationId(int id) => 3000000 + id;

  static const _prayerChannelId = 'prayer_reminders';
  static const _prayerChannelName = 'Prayer reminders';
  static const _readingChannelId = 'reading_reminders';
  static const _readingChannelName = 'Reading reminders';

  Future<void> scheduleForPrayerSchedule(PrayerSchedule schedule) async {
    if (!supported) return;
    await cancelForPrayerSchedule(schedule.id);
    for (final wd in schedule.weekdays) {
      final localNext = _nextWeekdayAt(wd, schedule.time, DateTime.now());
      if (localNext == null) continue;
      final scheduledDate = tz.TZDateTime.from(localNext, tz.local);
      await _plugin.zonedSchedule(
        id: _prayerNotificationId(schedule.id) + wd,
        title: schedule.title,
        body: 'Time to pray together',
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(_prayerChannelId, _prayerChannelName,
              channelDescription: 'Reminders for your prayer schedule',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  Future<void> cancelForPrayerSchedule(int scheduleId) async {
    if (!supported) return;
    // Weekdays 0..6 each have their own id.
    for (var wd = 0; wd < 7; wd++) {
      await _plugin.cancel(id: _prayerNotificationId(scheduleId) + wd);
    }
  }

  Future<void> scheduleForReadingPlan(ReadingPlan plan) async {
    if (!supported) return;
    await cancelForReadingPlan(plan.id);
    final start = plan.startDate;
    final end = plan.endDate;
    var day = DateTime(start.year, start.month, start.day);
    while (!day.isAfter(end)) {
      final scheduledDate = tz.TZDateTime.from(day, tz.local);
      if (scheduledDate.isAfter(DateTime.now())) {
        await _plugin.zonedSchedule(
          id: _readingNotificationId(plan.id) + day.day,
          title: plan.title,
          body: 'Today\'s reading is due',
          scheduledDate: scheduledDate,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(_readingChannelId, _readingChannelName,
                channelDescription: 'Reminders for your reading plan',
                importance: Importance.defaultImportance,
                priority: Priority.defaultPriority),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      day = day.add(const Duration(days: 1));
    }
  }

  Future<void> cancelForReadingPlan(int planId) async {
    if (!supported) return;
    // Reading ids use a subset; cancel a safe range of days.
    for (var d = 0; d < 32; d++) {
      await _plugin.cancel(id: _readingNotificationId(planId) + d);
    }
  }

  DateTime? _nextWeekdayAt(int weekday, String time, DateTime now) {
    final parts = time.split(':');
    final hh = int.parse(parts[0]);
    final mm = int.parse(parts[1]);
    var candidate = DateTime(now.year, now.month, now.day, hh, mm);
    // python weekday Mon=0..Sun=6; Dart DateTime.weekday Mon=1..Sun=7
    final dartWd = weekday + 1;
    var add = (dartWd - candidate.weekday) % 7;
    if (add == 0 && !candidate.isAfter(now)) add = 7;
    candidate = candidate.add(Duration(days: add));
    return candidate;
  }
}

final reminderServiceProvider = Provider<LocalReminderService>((ref) {
  return LocalReminderService();
});
