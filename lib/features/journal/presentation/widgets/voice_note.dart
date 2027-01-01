import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../data/chat_providers.dart';
import '../../data/media_store.dart';
import '../../data/voice_player.dart';
import '../../domain/chat_message.dart';
import '../../../../shared/dates.dart';

/// Plays the voice note of a message.
class VoiceNote extends ConsumerStatefulWidget {
  const VoiceNote({super.key, required this.message, required this.color});

  final ChatMessage message;
  final Color color;

  @override
  ConsumerState<VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends ConsumerState<VoiceNote> {
  @override
  void initState() {
    super.initState();
    _download();
  }

  /// Ahead of time, so that it plays at once and without a connection.
  Future<void> _download() async {
    try {
      await ref
          .read(mediaStoreProvider)
          .load(widget.message.voiceRef!, MediaVariant.audio);
    } catch (_) {
      // Tried again when playing it or reconnecting.
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(chatConnectionProvider.select((c) => c.connected),
        (_, connected) {
      if (connected) _download();
    });
    final message = widget.message;
    final isCurrent = ref.watch(
        voicePlayerProvider.select((p) => p.current == message.localId));
    final player =
        isCurrent ? ref.watch(voicePlayerProvider) : ref.read(voicePlayerProvider);
    final playing = isCurrent && player.playing;
    final length =
        isCurrent ? player.duration : message.voice?.duration;
    final position = isCurrent ? player.position : Duration.zero;
    final progress = length == null || length == Duration.zero
        ? 0.0
        : (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0);

    return Row(
      children: [
        IconButton(
          onPressed: () => player.toggle(message),
          tooltip: playing ? 'Pause' : 'Play voice note',
          icon: isCurrent && player.loading
              ? SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: widget.color),
                )
              : Icon(
                  isCurrent && player.failed
                      ? Icons.refresh
                      : playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                  size: 28,
                  color: widget.color,
                ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: isCurrent
                  ? (tap) => player.seek(
                      (tap.localPosition.dx / constraints.maxWidth).clamp(0, 1))
                  : (_) => player.toggle(message),
              child: SizedBox(
                height: 32,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: WaveformPainter(
                    levels: message.voice?.waveform ?? const [],
                    progress: progress,
                    color: widget.color,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // As wide as the speed button, so nothing moves when it appears.
        SizedBox(
          width: 40,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                switch (position > Duration.zero ? position : length) {
                  null => '',
                  final shown => formatLength(shown),
                },
                style: AppTextStyles.labelCaps.copyWith(
                  color: NeuColors.onSurfaceVariant,
                  letterSpacing: 0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Visibility.maintain(
                visible: isCurrent,
                child: Semantics(
                  button: true,
                  label: 'Playback speed',
                  // The room around it belongs to it too.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: player.nextSpeed,
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(0, 2, 0, 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: NeuColors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        '${player.speed.toStringAsFixed(player.speed % 1 == 0 ? 0 : 1)}×',
                        style: AppTextStyles.labelCaps.copyWith(
                            color: NeuColors.onSurface, letterSpacing: 0),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Draws [levels] from 0 to 100 as bars. Recordings from before they were
/// measured get a row of dots.
class WaveformPainter extends CustomPainter {
  WaveformPainter({
    required this.levels,
    required this.color,
    this.progress = 0,
  });

  final List<int> levels;
  final Color color;
  final double progress;

  static const _step = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final count = max(1, size.width ~/ _step);
    final step = size.width / count;
    final paint = Paint()
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final level =
          levels.isEmpty ? 0 : levels[i * levels.length ~/ count];
      final height = max(0.5, level / 100 * (size.height - 4));
      final x = (i + 0.5) * step;
      paint.color = (i + 0.5) / count <= progress
          ? color
          : NeuColors.onSurfaceVariant.withValues(alpha: 0.45);
      canvas.drawLine(Offset(x, (size.height - height) / 2),
          Offset(x, (size.height + height) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(WaveformPainter old) =>
      old.levels != levels || old.progress != progress || old.color != color;
}
