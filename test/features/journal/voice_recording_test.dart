import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

import 'package:ourhub/features/journal/data/voice_recorder.dart';

void main() {
  test('records AAC where the device supports it', () async {
    expect(await pickVoiceEncoder((_) async => true), AudioEncoder.aacLc);
  });

  test('falls back to Opus where AAC is missing, as in Firefox', () async {
    expect(await pickVoiceEncoder((e) async => e == AudioEncoder.opus),
        AudioEncoder.opus);
  });

  test('the waveform looks the same for levels of phones and browsers', () {
    const phone = [-60.0, -41.0, -26.0, -32.0];
    final browser = [for (final level in phone) level - 20];
    expect(waveform(phone), [0, 50, 100, 80]);
    expect(waveform(browser), waveform(phone));
  });

  test('silence stays flat', () {
    expect(waveform([-160, double.negativeInfinity, -101]), [0, 0, 0]);
    expect(waveform([]), isEmpty);
  });

  test('a long recording keeps short peaks', () {
    final bars = waveform(List.filled(1000, -80.0)..[503] = -20);
    expect(bars, hasLength(60));
    expect(bars.where((bar) => bar == 100), hasLength(1));
  });
}
