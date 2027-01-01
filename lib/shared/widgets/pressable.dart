import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// Anything that can be tapped: it gives way a little under the finger, has a
/// name for screen readers, works with the keyboard and is big enough to hit.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.selected,
    this.minSize = 48,
    this.radius = 12,
    this.onLongPress,
  });

  /// Null while it can't be used.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  /// What a screen reader says instead of the text in [child].
  final String? label;
  final bool? selected;
  final double minSize;

  /// Of the outline that shows the keyboard focus.
  final double radius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _focused = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.label,
        excludeSemantics: widget.label != null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor:
              enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onShowFocusHighlight: (focused) =>
              setState(() => _focused = focused),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) => widget.onTap?.call()),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled ? (_) => _press(true) : null,
            onTapUp: enabled ? (_) => _press(false) : null,
            onTapCancel: enabled ? () => _press(false) : null,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            child: AnimatedScale(
              scale: _pressed && !Motion.isReduced(context) ? 0.97 : 1,
              duration: Motion.press,
              curve: Motion.curve,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minWidth: widget.minSize, minHeight: widget.minSize),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.radius),
                    border: _focused
                        ? Border.all(color: NeuColors.primary, width: 2)
                        : null,
                  ),
                  child: Align(
                      widthFactor: 1, heightFactor: 1, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
