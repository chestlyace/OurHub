import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:ourhub/core/services/device_time_zone.dart';

void main() {
  tzdata.initializeTimeZones();
  final from = DateTime.utc(2027);

  Duration Function(DateTime) offsetsOf(String name) => (instant) =>
      tz.TZDateTime.from(instant, tz.getLocation(name)).timeZoneOffset;

  for (final name in [
    'Africa/Lagos',
    'America/New_York',
    'America/Phoenix',
    'Europe/London',
    'Asia/Kolkata',
    'Australia/Sydney',
  ]) {
    test('finds a zone with the same clock as $name', () {
      final found = matchTimeZone(offsetsOf(name), from)!;
      for (var day = 0; day < 365; day++) {
        final instant = from.add(Duration(days: day));
        expect(offsetsOf(found)(instant), offsetsOf(name)(instant));
      }
    });
  }

  test('names the default zone when it fits', () {
    expect(matchTimeZone((_) => const Duration(hours: 1), from), 'Africa/Lagos');
  });

  test('gives no answer for an offset no zone has', () {
    expect(matchTimeZone((_) => const Duration(minutes: 7), from), isNull);
  });
}
