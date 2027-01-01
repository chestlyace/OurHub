import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../domain/chat_message.dart';
import 'chat_providers.dart';
import 'media_store.dart';
import 'playable_audio.dart';

/// Plays voice notes. There is one for the whole app, so starting a voice note
/// stops the one before it.
class VoicePlayer extends ChangeNotifier {
  VoicePlayer(this._media);

  static const _speeds = [1.0, 1.5, 2.0];

  final MediaStore _media;
  late final _player = _createPlayer();

  /// The message whose voice note is loaded.
  String? current;
  bool loading = false;
  bool failed = false;
  bool playing = false;
  Duration position = Duration.zero;
  Duration? duration;
  double speed = _speeds.first;
  bool _disposed = false;
  final _subscriptions = <StreamSubscription<Object?>>[];

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    _subscriptions
      ..add(player.positionStream.listen((value) {
        position = value;
        _changed();
      }))
      ..add(player.durationStream.listen((value) {
        duration = value ?? duration;
        _changed();
      }))
      ..add(player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          player.pause();
          player.seek(Duration.zero);
        }
        playing = state.playing &&
            state.processingState != ProcessingState.completed;
        _changed();
      }));
    return player;
  }

  Future<void> toggle(ChatMessage message) async {
    if (current == message.localId && !failed) {
      if (loading) return;
      return playing ? _player.pause() : _player.play();
    }
    current = message.localId;
    loading = true;
    failed = false;
    position = Duration.zero;
    duration = message.voice?.duration;
    _changed();
    try {
      if (playing) await _player.pause();
      final bytes =
          await _media.load(message.voiceRef!, MediaVariant.audio);
      if (current != message.localId) return; // Another one was chosen.
      await _player
          .setAudioSource(AudioSource.uri(await playableAudio(bytes)));
      await _player.setSpeed(speed);
      if (current != message.localId) return;
      loading = false;
      _changed();
      // Completes when it ends, not when it starts.
      unawaited(_player.play());
    } catch (e) {
      if (current != message.localId) return;
      debugPrint('Could not play a voice note: $e');
      loading = false;
      failed = true;
      _changed();
    }
  }

  Future<void> pause() => _player.pause();

  void seek(double fraction) {
    final length = duration;
    if (length != null && !loading) _player.seek(length * fraction);
  }

  void nextSpeed() {
    speed = _speeds[(_speeds.indexOf(speed) + 1) % _speeds.length];
    _player.setSpeed(speed);
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    if (_subscriptions.isNotEmpty) _player.dispose();
    super.dispose();
  }
}

final voicePlayerProvider = ChangeNotifierProvider<VoicePlayer>((ref) {
  // Also stops playing when somebody signs out.
  ref.watch(chatSyncProvider);
  return VoicePlayer(ref.watch(mediaStoreProvider));
});
