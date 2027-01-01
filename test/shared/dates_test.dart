import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/shared/dates.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final device = binding.platformDispatcher;
  final now = DateTime(2027, 1, 1, 12);

  void use(String country, {bool clock24 = true}) {
    device.localeTestValue = Locale('en', country);
    device.alwaysUse24HourFormatTestValue = clock24;
    addTearDown(device.clearAllTestValues);
  }

  test('times follow the clock of the device', () {
    use('NG');
    expect(formatTime(DateTime(2027, 1, 1, 14, 5)), '14:05');
    expect(formatClock('08:00'), '08:00');
    use('NG', clock24: false);
    expect(formatTime(DateTime(2027, 1, 1, 14, 5)), '2:05 PM');
    expect(formatTime(DateTime(2027, 1, 1)), '12:00 AM');
    expect(formatClock('12:30'), '12:30 PM');
  });

  test('dates follow the order of the country', () {
    use('NG');
    expect(formatDate(now), '1 January 2027');
    expect(formatShortDate(DateTime(2027, 1, 8), now: now), 'Fri 8 Jan');
    expect(formatShortDate(DateTime(2028, 1, 8), now: now), 'Sat 8 Jan 2028');
    use('US');
    expect(formatDate(now), 'January 1, 2027');
    expect(formatShortDate(DateTime(2027, 1, 8), now: now), 'Fri, Jan 8');
  });

  test('the week starts as it does in the country', () {
    use('NG');
    expect(weekOrder, [1, 2, 3, 4, 5, 6, 7]);
    expect(weekStart(now), DateTime(2026, 12, 28));
    expect(const AppLocalizations().firstDayOfWeekIndex, 1);
    use('US');
    expect(weekOrder, [7, 1, 2, 3, 4, 5, 6]);
    expect(weekStart(now), DateTime(2026, 12, 27));
    expect(const AppLocalizations().firstDayOfWeekIndex, 0);
    use('EG');
    expect(weekOrder.first, DateTime.saturday);
    expect(weekStart(now), DateTime(2026, 12, 26));
  });

  test('near days have names', () {
    use('NG');
    String past(int days) => formatDay(DateTime(2027, 1, 1 - days), now: now);
    expect([past(0), past(1), past(6), past(7)],
        ['Today', 'Yesterday', 'Saturday', '25 December 2026']);
    String coming(int days) =>
        formatComingDay(DateTime(2027, 1, 1 + days), now: now);
    expect([coming(0), coming(1), coming(2)],
        ['Today', 'Tomorrow', 'Sun 3 Jan']);
    expect(countdown(DateTime(2027, 1, 13), now: now), 'in 12 days');
  });
}
