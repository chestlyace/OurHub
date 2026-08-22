import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.voiceUrl,
    this.accentColor = NeuColors.primary,
  });

  final String voiceUrl;
  final Color accentColor;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer>
    with SingleTickerProviderStateMixin {
  final _waveformKey = GlobalKey();

  late final AudioPlayer _player;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      await _player.setUrl(widget.voiceUrl);
      _player.positionStream.listen((pos) {
        if (mounted) setState(() => _position = pos);
      });
      _player.durationStream.listen((dur) {
        if (dur != null && mounted) setState(() => _duration = dur);
      });
      _player.playerStateStream.listen((state) {
        if (mounted) {
          setState(() {
            _isPlaying = state.playing;
            if (state.processingState == ProcessingState.completed) {
              _isPlaying = false;
              _position = Duration.zero;
            }
          });
        }
      });
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  String _formatDuration(Duration d) {
    final min = d.inMinutes;
    final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  void _onSeekTap(TapDownDetails details) {
    final box = _waveformKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final dx = details.localPosition.dx;
    final fraction = (dx / box.size.width).clamp(0.0, 1.0);
    _player.seek(_duration * fraction);
  }

  void _onSeekDrag(DragUpdateDetails details) {
    final box = _waveformKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final dx = details.localPosition.dx;
    final fraction = (dx / box.size.width).clamp(0.0, 1.0);
    _player.seek(_duration * fraction);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return NeuWell(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 16, color: NeuColors.error),
            const SizedBox(width: 6),
            Text(
              'Failed to load voice note',
              style: AppTextStyles.labelCaps.copyWith(color: NeuColors.error),
            ),
          ],
        ),
      );
    }

    if (_isLoading) {
      return NeuWell(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: widget.accentColor,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Loading...',
              style: AppTextStyles.labelCaps.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final progress = _duration.inMilliseconds > 0
        ? _position.inMilliseconds / _duration.inMilliseconds
        : 0.0;

    // Countdown: show remaining time when playing, total when paused
    final displayDuration =
        _isPlaying ? (_duration - _position) : _duration;

    return NeuWell(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          // Play button + duration stacked vertically
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _togglePlay,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 20,
                      color: widget.accentColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _formatDuration(displayDuration),
                style: AppTextStyles.labelCaps.copyWith(
                  color: NeuColors.onSurfaceVariant,
                  fontSize: 10,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          // Waveform
          Expanded(
            child: GestureDetector(
              onTapDown: _onSeekTap,
              onHorizontalDragUpdate: _onSeekDrag,
              child: SizedBox(
                key: _waveformKey,
                height: 32,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return CustomPaint(
                      size: Size(constraints.maxWidth, 32),
                      painter: _WaveformPainter(
                        progress: progress.clamp(0.0, 1.0),
                        playedColor: widget.accentColor,
                        unplayedColor:
                            widget.accentColor.withValues(alpha: 0.2),
                        barCount: 40,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.progress,
    required this.playedColor,
    required this.unplayedColor,
    required this.barCount,
  });

  final double progress;
  final Color playedColor;
  final Color unplayedColor;
  final int barCount;

  @override
  void paint(Canvas canvas, Size size) {
    final barWidth = size.width / barCount;
    final spacing = barWidth * 0.3;
    final effectiveBarWidth = barWidth - spacing;
    final maxHeight = size.height;
    final centerY = maxHeight / 2;

    final random = Random(42);
    final heights = List.generate(barCount, (i) {
      final h = (0.3 + random.nextDouble() * 0.7) * maxHeight;
      return h;
    });

    for (int i = 0; i < barCount; i++) {
      final x = i * barWidth;
      final h = heights[i];
      final isPlayed = (i / barCount) <= progress;
      final paint = Paint()
        ..color = isPlayed ? playedColor : unplayedColor
        ..strokeWidth = effectiveBarWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x + effectiveBarWidth / 2, centerY - h / 2),
        Offset(x + effectiveBarWidth / 2, centerY + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
