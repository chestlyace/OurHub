import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _preferred = 'Africa/Lagos';

/// A time zone name for this device, or null if none fits. Flutter only tells
/// the offset, so it may be a neighbour with the same clock all year.
String? deviceTimeZone() {
  if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
  return matchTimeZone(
      (instant) => instant.toLocal().timeZoneOffset, DateTime.now().toUtc());
}

/// The zone whose offsets equal [offsetAt] on every day of the year after [from].
String? matchTimeZone(
    Duration Function(DateTime instant) offsetAt, DateTime from) {
  final offsets = {
    for (var day = 0; day < 365; day++)
      from.add(Duration(days: day)): offsetAt(from.add(Duration(days: day))),
  };
  bool fits(String name) {
    final location = tz.getLocation(name);
    return offsets.entries.every((e) =>
        tz.TZDateTime.from(e.key, location).timeZoneOffset == e.value);
  }

  for (final name in [_preferred, ...tz.timeZoneDatabase.locations.keys]) {
    if (fits(name)) return name;
  }
  return null;
}
