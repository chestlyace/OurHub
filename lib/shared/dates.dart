import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'browser_clock_stub.dart'
    if (dart.library.js_interop) 'browser_clock_web.dart';

// Dates and times in the words of the app and in the order, clock and week of
// the device.

const weekdayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday', //
];
const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

PlatformDispatcher get _device =>
    SchedulerBinding.instance.platformDispatcher;

/// Countries where the week starts on Sunday or Saturday (Unicode CLDR).
/// Everywhere else it is Monday.
const _sundayFirst = {
  'AG', 'AS', 'BD', 'BR', 'BS', 'BT', 'BW', 'BZ', 'CA', 'CO', 'DM', 'DO', //
  'ET', 'GT', 'GU', 'HK', 'HN', 'ID', 'IL', 'IN', 'JM', 'JP', 'KE', 'KH',
  'KR', 'LA', 'MH', 'MM', 'MO', 'MT', 'MX', 'MZ', 'NI', 'NP', 'PA', 'PE',
  'PH', 'PK', 'PR', 'PT', 'PY', 'SA', 'SG', 'SV', 'TH', 'TT', 'TW', 'UM',
  'US', 'VE', 'VI', 'WS', 'YE', 'ZA', 'ZW',
};
const _saturdayFirst = {
  'AF', 'BH', 'DJ', 'DZ', 'EG', 'IQ', 'IR', 'JO', 'KW', 'LY', 'OM', 'QA', //
  'SD', 'SY',
};
const _monthFirst = {'US', 'AS', 'GU', 'PR', 'UM', 'VI', 'PH', 'CA'};

String get _country => _device.locale.countryCode ?? '';

/// As in [DateTime.weekday].
int get firstWeekday => _sundayFirst.contains(_country)
    ? DateTime.sunday
    : _saturdayFirst.contains(_country)
        ? DateTime.saturday
        : DateTime.monday;

/// The seven weekdays in the order of the device, as in [DateTime.weekday].
List<int> get weekOrder =>
    [for (var i = 0; i < 7; i++) (firstWeekday - 1 + i) % 7 + 1];

/// The first day of the week that [day] is in.
DateTime weekStart(DateTime day) => DateTime(
    day.year, day.month, day.day - (day.weekday - firstWeekday) % 7);

final _browserClock = kIsWeb ? browserUses24Hours() : null;

bool get uses24Hours => _browserClock ?? _device.alwaysUse24HourFormat;

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// Whole days from [now] to [day], whatever the clock does in between.
int daysUntil(DateTime day, {DateTime? now}) {
  final from = now ?? DateTime.now();
  return DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(from.year, from.month, from.day))
      .inDays;
}

/// "14:30" or "2:30 PM".
String formatTime(DateTime time) {
  final local = time.toLocal();
  final minute = local.minute.toString().padLeft(2, '0');
  if (uses24Hours) return '${local.hour.toString().padLeft(2, '0')}:$minute';
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  return '$hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
}

/// The same for a time that is stored as "14:30".
String formatClock(String time) {
  final [hour, minute, ...] = time.split(':').map(int.parse).toList();
  return formatTime(DateTime(2000, 1, 1, hour, minute));
}

String _inOrder(String day, String month, {required String between}) =>
    _monthFirst.contains(_country) ? '$month $day' : '$day$between$month';

/// "1 January 2027" or "January 1, 2027".
String formatDate(DateTime time) {
  final day = time.toLocal();
  final text =
      _inOrder('${day.day}', monthNames[day.month - 1], between: ' ');
  return _monthFirst.contains(_country)
      ? '$text, ${day.year}'
      : '$text ${day.year}';
}

/// "Fri 1 Jan" or "Fri, Jan 1", with the year when it isn't this one.
String formatShortDate(DateTime time, {DateTime? now}) {
  final day = time.toLocal();
  final weekday = weekdayNames[day.weekday - 1].substring(0, 3);
  final date = _inOrder('${day.day}', monthNames[day.month - 1].substring(0, 3),
      between: ' ');
  final comma = _monthFirst.contains(_country) ? ',' : '';
  final year =
      day.year == (now ?? DateTime.now()).year ? '' : '$comma ${day.year}';
  return '$weekday$comma $date$year';
}

/// A day that was: "Today", "Yesterday", "Tuesday" or its date.
String formatDay(DateTime time, {DateTime? now}) {
  final day = time.toLocal();
  return switch (daysUntil(day, now: now)) {
    0 => 'Today',
    -1 => 'Yesterday',
    > -7 && < 0 => weekdayNames[day.weekday - 1],
    _ => formatDate(day),
  };
}

/// A day that comes: "Today", "Tomorrow" or "Fri 1 Jan".
String formatComingDay(DateTime time, {DateTime? now}) {
  final day = time.toLocal();
  return switch (daysUntil(day, now: now)) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => formatShortDate(day, now: now),
  };
}

/// "today", "tomorrow" or "in 12 days".
String countdown(DateTime day, {DateTime? now}) =>
    switch (daysUntil(day.toLocal(), now: now)) {
      0 => 'today',
      1 => 'tomorrow',
      final days => 'in $days days',
    };

String formatMonth(DateTime month) =>
    '${monthNames[month.month - 1]} ${month.year}';

String formatLength(Duration length) =>
    '${length.inMinutes}:${(length.inSeconds % 60).toString().padLeft(2, '0')}';

/// `2027-01-31`, as the server writes a day.
String isoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Starts the week of Flutter's own date picker on the device's first day.
class AppLocalizations extends DefaultMaterialLocalizations {
  const AppLocalizations();

  @override
  int get firstDayOfWeekIndex => firstWeekday % 7;

  static const delegate = _AppLocalizationsDelegate();
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const AppLocalizations());

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
