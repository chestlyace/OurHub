import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../features/calendar/domain/calendar_event.dart';
import '../../features/notes/domain/note_page.dart' show ReminderCadence;
import '../../features/notes/domain/note_reminders.dart';
import '../../features/spiritual_life/domain/prayer_schedule.dart';
import '../../features/spiritual_life/domain/reading_plan.dart';
import 'device_time_zone.dart';

/// When a page's reminder next fires after [now]. Weekly reminders fire on
/// Mondays; monthly ones on [anchorDay], or on the last day of a month that is
/// too short. The server's web push follows the same rules
/// (server/push/reminders.py).
DateTime nextOccurrence(
    ReminderCadence cadence, int hour, int minute, DateTime now,
    {required int anchorDay}) {
  switch (cadence) {
    case ReminderCadence.daily:
      final today = DateTime(now.year, now.month, now.day, hour, minute);
      return today.isAfter(now)
          ? today
          : DateTime(now.year, now.month, now.day + 1, hour, minute);
    case ReminderCadence.weekly:
      return _nextWeekday(DateTime.monday, hour, minute, now);
    case ReminderCadence.monthly:
      DateTime inMonth(int month) {
        final lastDay = DateTime(now.year, month + 1, 0).day;
        return DateTime(
            now.year, month, min(anchorDay, lastDay), hour, minute);
      }
      final thisMonth = inMonth(now.month);
      return thisMonth.isAfter(now) ? thisMonth : inMonth(now.month + 1);
  }
}

DateTime _nextWeekday(int weekday, int hour, int minute, DateTime now) {
  final days = (weekday - now.weekday) % 7;
  final next = DateTime(now.year, now.month, now.day + days, hour, minute);
  return next.isAfter(now)
      ? next
      : DateTime(now.year, now.month, now.day + days + 7, hour, minute);
}

/// Phones limit how many notifications can wait (iOS to 64), so only the next
/// days of a plan are scheduled. Loading the plans again adds later ones.
const maxReadingReminders = 30;

/// The next reminders of [plan]: 8:00 on each of its days.
List<DateTime> readingReminderTimes(ReadingPlan plan, DateTime now) {
  final first = plan.startDate.isAfter(now) ? plan.startDate : now;
  final times = <DateTime>[];
  for (var i = 0; times.length < maxReadingReminders; i++) {
    final day = DateTime(first.year, first.month, first.day + i);
    if (day.isAfter(plan.endDate)) break;
    final time = DateTime(day.year, day.month, day.day, 8);
    if (time.isAfter(now)) times.add(time);
  }
  return times;
}

/// How many tasks at a time get a reminder, for the same reason.
const _maxTaskReminders = 20;

// All reminders share one notification ID space. Those of the notes are simply
// counted; each other type starts at an offset.
const _eventIds = 1000000;
const _prayerIds = 2000000;
const _readingIds = 3000000;
const _idsEnd = (1 << 31) - 1;

/// All messages share one notification, which the newest replaces.
const chatNotificationId = _idsEnd;

/// Comes back when the user taps that notification.
const chatPayload = 'chat';

/// Tasks and replies each have their own.
int alertNotificationId(int rev) => _idsEnd - 1 - rev % 1000;

int eventNotificationId(int eventId) => _eventIds + eventId;
int prayerNotificationId(int scheduleId, int weekday) =>
    _prayerIds + scheduleId * 7 + weekday;
int readingNotificationId(int planId, int index) =>
    _readingIds + planId * maxReadingReminders + index;

const _noteChannel = AndroidNotificationDetails(
  'note_reminders',
  'Note reminders',
  channelDescription: 'Reminders for your pages and tasks',
);
const _eventChannel = AndroidNotificationDetails(
  'event_reminders',
  'Event reminders',
  channelDescription: 'Reminders for your upcoming events',
  importance: Importance.high,
  priority: Priority.high,
);
const _prayerChannel = AndroidNotificationDetails(
  'prayer_reminders',
  'Prayer reminders',
  channelDescription: 'Reminders for your prayer schedule',
);
const _readingChannel = AndroidNotificationDetails(
  'reading_reminders',
  'Reading reminders',
  channelDescription: 'Reminders for your reading plan',
);

class LocalReminderService {
  LocalReminderService({bool? supported})
      : supported = supported ?? _platformSupported;

  static bool get _platformSupported =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.macOS =>
          true,
        _ => false,
      };

  /// False where notifications cannot be scheduled: browsers, Linux and
  /// Windows. Every call is then a no-op, and the UI hides its reminder
  /// controls.
  final bool supported;

  /// Called with the payload of a notification that was tapped.
  void Function(String? payload)? onTap;

  /// The payload of the notification that started the app, if one did.
  String? launchedBy;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (!supported || _initialized) return;

    final timeZone = deviceTimeZone();
    if (timeZone != null) tz.setLocalLocation(tz.getLocation(timeZone));

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (tap) => onTap?.call(tap.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      launchedBy = launch!.notificationResponse?.payload;
    }

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  Future<void> cancelAll() async {
    if (_initialized) await _plugin.cancelAll();
  }

  // The sync methods make this device match a freshly loaded list, including
  // what your partner has changed, turned off or deleted.

  Future<void> syncNotes(List<NoteReminder> reminders) {
    final now = DateTime.now();
    final pages = reminders.where((r) => r.cadence != null);
    final tasks = [
      for (final reminder in reminders)
        if (reminder.cadence == null && reminder.at.isAfter(now)) reminder,
    ]..sort((a, b) => a.at.compareTo(b.at));
    final wanted = [...pages, ...tasks.take(_maxTaskReminders)];
    // One after the other, so an older list never overwrites a newer one.
    return _notes = _notes.then((_) => _sync(0, _eventIds,
        wanted.indexed.toList(), (item) => _scheduleNote(item.$1, item.$2)));
  }

  Future<void> _notes = Future.value();

  Future<void> syncEvents(List<CalendarEvent> events) =>
      _sync(_eventIds, _prayerIds, events, scheduleForEvent);

  Future<void> syncPrayerSchedules(List<PrayerSchedule> schedules) =>
      _sync(_prayerIds, _readingIds, schedules, scheduleForPrayerSchedule);

  Future<void> syncReadingPlans(List<ReadingPlan> plans) =>
      _sync(_readingIds, _idsEnd, plans, scheduleForReadingPlan);

  Future<void> _sync<T>(int firstId, int endId, List<T> items,
      Future<void> Function(T) schedule) async {
    if (!_initialized) return;
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.id >= firstId && pending.id < endId) {
        await _plugin.cancel(id: pending.id);
      }
    }
    for (final item in items) {
      await schedule(item);
    }
  }

  Future<void> _scheduleNote(int id, NoteReminder reminder) {
    final at = reminder.at, cadence = reminder.cadence;
    return _schedule(
      id: id,
      title: reminder.title,
      body: reminder.body,
      at: cadence == null
          ? at
          : nextOccurrence(cadence, at.hour, at.minute, DateTime.now(),
              anchorDay: at.day),
      channel: _noteChannel,
      payload: notePayload(reminder.pageId),
      repeat: switch (cadence) {
        null => null,
        ReminderCadence.daily => DateTimeComponents.time,
        ReminderCadence.weekly => DateTimeComponents.dayOfWeekAndTime,
        // Repeating on the 29th to 31st would skip shorter months, so those
        // are scheduled one at a time, whenever the app starts.
        ReminderCadence.monthly =>
          at.day > 28 ? null : DateTimeComponents.dayOfMonthAndTime,
      },
    );
  }

  /// Schedules the one-shot reminder for [event] (start minus lead time), or
  /// cancels it when there is none or its time has passed.
  Future<void> scheduleForEvent(CalendarEvent event) async {
    if (!_initialized) return;
    await cancelForEvent(event.id);
    final fireAt = event.reminderFireAt;
    if (fireAt == null || !fireAt.isAfter(DateTime.now())) return;

    await _schedule(
      id: eventNotificationId(event.id),
      title: event.title,
      body: event.location == null || event.location!.isEmpty
          ? 'Coming up: ${event.title}'
          : '${event.title} • ${event.location}',
      at: fireAt,
      channel: _eventChannel,
    );
  }

  Future<void> cancelForEvent(int eventId) async {
    if (!_initialized) return;
    await _plugin.cancel(id: eventNotificationId(eventId));
  }

  /// (Re)schedules the weekly notifications for [schedule], or cancels them
  /// when its reminder is off.
  Future<void> scheduleForPrayerSchedule(PrayerSchedule schedule) async {
    if (!_initialized) return;
    await cancelForPrayerSchedule(schedule.id);
    if (!schedule.reminderEnabled) return;

    final [hour, minute, ...] =
        schedule.time.split(':').map(int.parse).toList();
    for (final weekday in schedule.weekdays) {
      await _schedule(
        id: prayerNotificationId(schedule.id, weekday),
        title: schedule.title,
        body: 'Time to pray together',
        // Weekdays are stored as Mon=0; DateTime counts from Mon=1.
        at: _nextWeekday(weekday + 1, hour, minute, DateTime.now()),
        channel: _prayerChannel,
        repeat: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  Future<void> cancelForPrayerSchedule(int scheduleId) async {
    if (!_initialized) return;
    for (var weekday = 0; weekday < 7; weekday++) {
      await _plugin.cancel(id: prayerNotificationId(scheduleId, weekday));
    }
  }

  /// (Re)schedules the next daily notifications for [plan], or cancels them
  /// when its reminder is off.
  Future<void> scheduleForReadingPlan(ReadingPlan plan) async {
    if (!_initialized) return;
    await cancelForReadingPlan(plan.id);
    if (!plan.reminderEnabled) return;

    for (final (i, time)
        in readingReminderTimes(plan, DateTime.now()).indexed) {
      await _schedule(
        id: readingNotificationId(plan.id, i),
        title: plan.title,
        body: 'Today\'s reading is due',
        at: time,
        channel: _readingChannel,
      );
    }
  }

  Future<void> cancelForReadingPlan(int planId) async {
    if (!_initialized) return;
    for (var i = 0; i < maxReadingReminders; i++) {
      await _plugin.cancel(id: readingNotificationId(planId, i));
    }
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required AndroidNotificationDetails channel,
    DateTimeComponents? repeat,
    String? payload,
  }) =>
      _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: NotificationDetails(
          android: channel,
          iOS: const DarwinNotificationDetails(),
          macOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: repeat,
        payload: payload,
      );
}

final reminderServiceProvider = Provider<LocalReminderService>((ref) {
  return LocalReminderService();
});
