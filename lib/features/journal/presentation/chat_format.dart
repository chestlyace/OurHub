import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';

const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday', //
];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// A color like `#adc6ff`, or the app's own when there is none.
Color favoriteColor(String? hex) {
  final value = int.tryParse(hex?.replaceFirst('#', '') ?? '', radix: 16);
  return value == null ? NeuColors.primary : Color(0xFF000000 | value);
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String formatTime(DateTime time) {
  final local = time.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

String formatDay(DateTime time, {DateTime? now}) {
  final day = time.toLocal();
  final today = now ?? DateTime.now();
  if (sameDay(day, today)) return 'Today';
  if (sameDay(day, DateTime(today.year, today.month, today.day - 1))) {
    return 'Yesterday';
  }
  if (day.isAfter(DateTime(today.year, today.month, today.day - 6))) {
    return _weekdays[day.weekday - 1];
  }
  return '${day.day} ${_months[day.month - 1]} ${day.year}';
}

String formatLength(Duration length) =>
    '${length.inMinutes}:${(length.inSeconds % 60).toString().padLeft(2, '0')}';
