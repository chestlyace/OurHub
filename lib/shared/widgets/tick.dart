import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// A circle that fills while a check draws itself in it.
class Tick extends StatelessWidget {
  const Tick({super.key, required this.done, this.size = 24, this.color});

  final bool done;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder(
      tween: Tween<double>(end: done ? 1 : 0),
      duration: Motion.of(context, Motion.tick),
      curve: Motion.curve,
      builder: (context, progress, _) => CustomPaint(
        size: Size.square(size),
        painter: _TickPainter(progress, color ?? NeuColors.primary),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.progress, this.color);

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width / 12
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(
        center,
        radius - line.strokeWidth,
        line
          ..color =
              Color.lerp(NeuColors.onSurfaceVariant, color, progress)!);
    if (progress == 0) return;
    canvas.drawCircle(center, (radius - line.strokeWidth / 2) * progress,
        Paint()..color = color);
    final check = Path()
      ..moveTo(size.width * 0.29, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.71, size.height * 0.36);
    final measured = check.computeMetrics().first;
    canvas.drawPath(
        measured.extractPath(0, measured.length * progress),
        line
          ..strokeWidth = size.width / 10
          ..color = NeuColors.background);
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.progress != progress || old.color != color;
}
