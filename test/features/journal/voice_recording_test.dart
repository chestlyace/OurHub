import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

import 'package:ourhub/features/journal/domain/voice_recording.dart';

void main() {
  test('records AAC where the device supports it', () async {
    expect(await pickVoiceEncoder((_) async => true), AudioEncoder.aacLc);
  });

  test('falls back to Opus where AAC is missing, as in Firefox', () async {
    expect(await pickVoiceEncoder((e) async => e == AudioEncoder.opus),
        AudioEncoder.opus);
  });

  test('WebM voice notes are served as M4A so every device can play them', () {
    expect(
      playableVoiceUrl('https://res.cloudinary.com/demo/video/upload/v1/a.webm'),
      'https://res.cloudinary.com/demo/video/upload/v1/a.m4a',
    );
  });

  test('other voice notes keep their URL', () {
    const url = 'https://res.cloudinary.com/demo/video/upload/v1/a.m4a';
    expect(playableVoiceUrl(url), url);
  });
}
