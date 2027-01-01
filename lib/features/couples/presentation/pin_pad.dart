import 'dart:math';

import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/neu_well.dart';
import '../../../shared/widgets/pressable.dart';

/// How many digits of the PIN were entered, never which.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.count, required this.checking});

  final int count;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: checking ? 'Checking' : '$count of 4',
      child: AnimatedOpacity(
        opacity: checking ? 0.5 : 1,
        duration: Motion.fade,
        child: NeuWell(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          borderRadius: 9999,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [for (var i = 0; i < 4; i++) _dot(context, i < count)],
          ),
        ),
      ),
    );
  }

  Widget _dot(BuildContext context, bool filled) => DecoratedBox(
        decoration: BoxDecoration(
          color: NeuColors.surfaceContainerHighest,
          shape: BoxShape.circle,
          border: Border.all(
              color: NeuColors.outlineVariant.withValues(alpha: 0.3)),
        ),
        child: AnimatedScale(
          scale: filled ? 1 : 0,
          duration: Motion.of(context, Motion.press),
          curve: Motion.curve,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: NeuColors.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: NeuColors.primary.withValues(alpha: 0.5),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
        ),
      );
}

/// Shakes [child] once each time [times] goes up.
class Shake extends StatefulWidget {
  const Shake({super.key, required this.times, required this.child});

  final int times;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(vsync: this, duration: Motion.shake, value: 1);

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.times > old.times && !Motion.isReduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          return Transform.translate(
            offset: Offset(sin(t * 6 * pi) * 10 * (1 - t), 0),
            child: child,
          );
        },
        child: widget.child,
      );
}

class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.keySize,
    required this.onDigit,
    required this.onDelete,
    this.onBiometrics,
  });

  final double keySize;
  final void Function(String digit) onDigit;
  final VoidCallback onDelete;

  /// Null where a fingerprint or face can't open the app.
  final VoidCallback? onBiometrics;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final digits in ['123', '456', '789'])
        [for (final digit in digits.split('')) _digit(digit)],
      [
        onBiometrics == null
            ? SizedBox(width: keySize)
            : _icon(Icons.fingerprint, 'Use fingerprint or face',
                onBiometrics!),
        _digit('0'),
        _icon(Icons.backspace_outlined, 'Delete', onDelete),
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: _gap,
      children: [
        for (final row in rows)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: row,
          ),
      ],
    );
  }

  Widget _digit(String digit) => _key(
        onTap: () => onDigit(digit),
        child: Text(
          digit,
          textScaler: TextScaler.noScaling,
          style: AppTextStyles.headlineLgMobile
              .copyWith(color: NeuColors.onSurface),
        ),
      );

  Widget _icon(IconData icon, String label, VoidCallback onTap) => _key(
        onTap: onTap,
        label: label,
        child: Icon(icon, color: NeuColors.onSurfaceVariant, size: 28),
      );

  Widget _key({
    required VoidCallback onTap,
    required Widget child,
    String? label,
  }) =>
      Pressable(
        onTap: onTap,
        label: label,
        radius: keySize / 2,
        child: Container(
          width: keySize,
          height: keySize,
          alignment: Alignment.center,
          decoration: neuExtrudedCircle(spread: 3, blur: 6),
          child: child,
        ),
      );
}
