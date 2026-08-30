import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class NeuButton extends StatefulWidget {
  const NeuButton({
    super.key,
    required this.onTap,
    this.child,
    this.size = 48,
    this.circle = true,
    this.color,
    this.expanded = false,
    this.padding,
    this.alignment = Alignment.center,
  });

  final VoidCallback onTap;
  final Widget? child;
  final double size;
  final bool circle;
  final Color? color;
  final bool expanded;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;

  @override
  State<NeuButton> createState() => _NeuButtonState();
}

class _NeuButtonState extends State<NeuButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: widget.expanded ? null : widget.size,
      height: widget.size,
      alignment: widget.alignment,
      padding: widget.padding,
      decoration: widget.circle
          ? BoxDecoration(
              color: widget.color ?? NeuColors.surface,
              shape: BoxShape.circle,
              boxShadow: _pressed
                  ? NeuShadows.pressed()
                  : NeuShadows.extruded(spread: 3, blur: 6),
            )
          : BoxDecoration(
              color: widget.color ?? NeuColors.surface,
              borderRadius: BorderRadius.circular(12),
              boxShadow: _pressed
                  ? NeuShadows.pressed()
                  : NeuShadows.extruded(spread: 3, blur: 6),
            ),
      child: widget.child,
    );

    final gesture = GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: content,
    );

    return widget.expanded
        ? SizedBox(width: double.infinity, child: gesture)
        : gesture;
  }
}

class NeuPillButton extends StatefulWidget {
  const NeuPillButton({
    super.key,
    required this.onTap,
    required this.child,
    this.padding,
    this.color,
    this.active = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final bool active;

  @override
  State<NeuPillButton> createState() => _NeuPillButtonState();
}

class _NeuPillButtonState extends State<NeuPillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: widget.padding ??
            const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: widget.active
              ? NeuColors.primaryContainer
              : (widget.color ?? NeuColors.surface),
          borderRadius: BorderRadius.circular(9999),
          boxShadow: _pressed
              ? NeuShadows.pressed()
              : widget.active
                  ? []
                  : NeuShadows.extrudedSmall(),
        ),
        child: widget.child,
      ),
    );
  }
}
