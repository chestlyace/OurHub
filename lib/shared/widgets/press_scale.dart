import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// Gives way a little under the finger. A quick tap, which is over before the
/// next frame, still shows the whole movement.
mixin GivesWay<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController _press;
  late final Animation<double> pressScale;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(vsync: this, duration: Motion.press)
      ..addStatusListener((status) {
        if (status.isCompleted && !_held) _press.reverse();
      });
    pressScale = _press
        .drive(CurveTween(curve: Motion.curve))
        .drive(Tween(begin: 1, end: 0.97));
  }

  void press(bool held) {
    if (_held == held) return;
    _held = held;
    if (held) {
      if (!Motion.isReduced(context)) _press.forward();
    } else if (_press.isCompleted) {
      _press.reverse();
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }
}

/// The same movement for Flutter's own buttons, which know when they are
/// [pressed].
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.pressed, required this.child});

  /// Fits [ButtonStyle.foregroundBuilder].
  static Widget builder(
          BuildContext context, Set<WidgetState> states, Widget? child) =>
      PressScale(
        pressed: states.contains(WidgetState.pressed),
        child: child ?? const SizedBox.shrink(),
      );

  final bool pressed;
  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin, GivesWay {
  @override
  void didUpdateWidget(PressScale old) {
    super.didUpdateWidget(old);
    press(widget.pressed);
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: pressScale, child: widget.child);
}
