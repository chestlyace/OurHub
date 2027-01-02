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

/// And how many events.
const maxEventReminders = 30;

typedef EventReminder = ({CalendarEvent event, DateTime at});

/// The next reminders of all [events], each time an event repeats having its
/// own. The server's web push follows the same rules.
List<EventReminder> eventReminders(List<CalendarEvent> events, DateTime now) {
  final reminders = <EventReminder>[];
  for (final event in events) {
    final lead = event.reminderLeadMinutes;
    if (lead == null) continue;
    final before = Duration(minutes: lead);
    reminders.addAll(event
        .occurrences(
            now.add(before), DateTime(now.year + 2, now.month, now.day))
        .map((o) => (event: event, at: o.start.subtract(before)))
        .where((reminder) => reminder.at.isAfter(now))
        .take(maxEventReminders));
  }
  reminders.sort((a, b) => a.at.compareTo(b.at));
  return reminders.take(maxEventReminders).toList();
}

// All reminders share one notification ID space. Those of the notes and the
// events are simply counted; each type starts at an offset.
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

/// News from the partner too.
int newsNotificationId(int newsId) => _idsEnd - 1001 - newsId % 1000;

/// The daily question. What is scheduled for the reading plans ends before it.
const questionNotificationId = _idsEnd - 3000;

/// Not one that repeats: that would also come on a day that is answered already.
const maxQuestionReminders = 14;
const questionHour = 9;

int eventNotificationId(int index) => _eventIds + index;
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
const _questionChannel = AndroidNotificationDetails(
  'daily_question',
  'Question of the day',
  channelDescription: 'Each morning, a question for the two of you',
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
        android: AndroidInitializationSettings('@drawable/ic_notification'),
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
    return _sync(0, _eventIds, wanted.indexed.toList(),
        (item) => _scheduleNote(item.$1, item.$2));
  }

  Future<void> syncEvents(List<CalendarEvent> events) =>
      _sync(
          _eventIds,
          _prayerIds,
          eventReminders(events, DateTime.now()).indexed.toList(),
          (item) => _scheduleEvent(item.$1, item.$2));

  Future<void> syncPrayerSchedules(List<PrayerSchedule> schedules) =>
      _sync(_prayerIds, _readingIds, schedules, _schedulePrayer);

  Future<void> syncReadingPlans(List<ReadingPlan> plans) =>
      _sync(_readingIds, questionNotificationId, plans, _scheduleReading);

  /// Reminds of the daily question from tomorrow on, or from today while
  /// there is still something to answer. Not at all without [wanted].
  Future<void> syncQuestion({required bool wanted, required bool answered}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, questionHour);
    final first = answered || !today.isAfter(now) ? 1 : 0;
    return _sync(
      questionNotificationId,
      questionNotificationId + maxQuestionReminders,
      [if (wanted) for (var i = 0; i < maxQuestionReminders; i++) i],
      (i) => _schedule(
        id: questionNotificationId + i,
        title: 'Question of the day',
        body: "Today's question is ready",
        at: DateTime(now.year, now.month, now.day + first + i, questionHour),
        channel: _questionChannel,
        payload: 'question',
      ),
    );
  }

  // One after the other, so an older list never overwrites a newer one.
  Future<void> _work = Future.value();

  Future<void> _sync<T>(int firstId, int endId, List<T> items,
      Future<void> Function(T) schedule) {
    if (!_initialized) return Future.value();
    return _work = _work.then((_) async {
      for (final pending in await _plugin.pendingNotificationRequests()) {
        if (pending.id >= firstId && pending.id < endId) {
          await _plugin.cancel(id: pending.id);
        }
      }
      for (final item in items) {
        await schedule(item);
      }
    }).catchError((Object e) {
      debugPrint('$e');
    });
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

  Future<void> _scheduleEvent(int index, EventReminder reminder) {
    final event = reminder.event;
    return _schedule(
      id: eventNotificationId(index),
      title: event.title,
      body: event.location == null || event.location!.isEmpty
          ? 'Coming up: ${event.title}'
          : '${event.title} • ${event.location}',
      at: reminder.at,
      channel: _eventChannel,
      payload: 'event-${event.id}',
    );
  }

  Future<void> _schedulePrayer(PrayerSchedule schedule) async {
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
        payload: 'prayer-${schedule.id}',
      );
    }
  }

  Future<void> _scheduleReading(ReadingPlan plan) async {
    if (!plan.reminderEnabled) return;
    for (final (i, time)
        in readingReminderTimes(plan, DateTime.now()).indexed) {
      await _schedule(
        id: readingNotificationId(plan.id, i),
        title: plan.title,
        body: 'Today\'s reading is due',
        at: time,
        channel: _readingChannel,
        payload: 'reading-${plan.id}',
      );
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
