import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../domain/chat_message.dart';

/// AAC plays everywhere, but some browsers (such as Firefox) only record Opus.
Future<AudioEncoder> pickVoiceEncoder(
  Future<bool> Function(AudioEncoder) isSupported,
) async =>
    await isSupported(AudioEncoder.aacLc)
        ? AudioEncoder.aacLc
        : AudioEncoder.opus;

// The quietest speech, compared with the loudest moment of the recording.
const _range = 30.0;

// Recordings that never get louder than this contain only background noise.
const _noise = -70.0;

/// Bars from 0 to 100 for [levels] in decibels, at most [count].
///
/// They are relative to the loudest moment, because phones and browsers
/// measure differently and report levels up to 20 decibels apart.
List<int> waveform(List<double> levels, {int count = 60}) {
  final loudest = levels.fold(_noise, max);
  int bar(double level) =>
      (((level - loudest + _range) / _range).clamp(0.0, 1.0) * 100).round();
  final bars = min(count, levels.length);
  return [
    for (var i = 0; i < bars; i++)
      bar(levels
          .sublist(i * levels.length ~/ bars, (i + 1) * levels.length ~/ bars)
          .reduce(max)),
  ];
}

class RecordingException implements Exception {
  const RecordingException(this.message);

  final String message;
}

/// Records one voice note at a time.
class VoiceRecorder extends ChangeNotifier {
  static const _levelInterval = Duration(milliseconds: 100);

  AudioRecorder? _recorder;
  StreamSubscription<Amplitude>? _levels;
  Timer? _clock;
  final _stopwatch = Stopwatch();
  bool _disposed = false;

  bool get isRecording => _stopwatch.isRunning;
  Duration get elapsed => _stopwatch.elapsed;

  /// In decibels.
  final levels = <double>[];

  /// Throws a [RecordingException] when it can't record.
  Future<void> start() async {
    final recorder = _recorder = AudioRecorder();
    try {
      if (!await recorder.hasPermission()) {
        throw const RecordingException(
            'Allow microphone access to record a voice note.');
      }
      // Browsers record to memory and ignore the path.
      final path = kIsWeb
          ? ''
          : '${(await getTemporaryDirectory()).path}/recording_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await recorder.start(
        RecordConfig(
          encoder: await pickVoiceEncoder(recorder.isEncoderSupported),
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      // In browsers a failed start is swallowed instead of thrown.
      if (kIsWeb && !await recorder.isRecording()) {
        throw const RecordingException('Could not start recording.');
      }
    } catch (e) {
      _recorder = null;
      recorder.dispose().ignore();
      if (e is RecordingException) rethrow;
      throw const RecordingException('Could not start recording.');
    }
    if (_disposed) {
      recorder.dispose().ignore();
      return;
    }
    levels.clear();
    _stopwatch
      ..reset()
      ..start();
    _levels = recorder
        .onAmplitudeChanged(_levelInterval)
        .listen((level) => levels.add(level.current));
    _clock = Timer.periodic(_levelInterval, (_) => notifyListeners());
    notifyListeners();
  }

  /// Returns the voice note, or null if it is too short to contain anything.
  Future<Attachment?> stop() async {
    final elapsed = _stopwatch.elapsed;
    final path = await _finish();
    if (path == null || elapsed < const Duration(milliseconds: 500)) {
      return null;
    }
    return Attachment.voice(
      await XFile(path).readAsBytes(),
      name: 'voice.${kIsWeb ? 'webm' : 'm4a'}',
      voice: VoiceInfo(duration: elapsed, waveform: waveform(levels)),
    );
  }

  Future<void> cancel() => _finish();

  Future<String?> _finish() async {
    _stopwatch.stop();
    _clock?.cancel();
    _levels?.cancel();
    final recorder = _recorder;
    _recorder = null;
    if (!_disposed) notifyListeners();
    final path = await recorder?.stop();
    recorder?.dispose().ignore();
    return path;
  }

  @override
  void dispose() {
    _disposed = true;
    _finish().ignore();
    super.dispose();
  }
}

final voiceRecorderProvider =
    ChangeNotifierProvider.autoDispose<VoiceRecorder>((ref) => VoiceRecorder());
