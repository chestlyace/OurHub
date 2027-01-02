import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../theme/motion.dart';
import 'pressable.dart';
import 'tick.dart';

/// Your own tick, which you can set and undo, next to your partner's, which
/// only they can change. When the second one arrives, it says so.
class ConfirmationRow extends ConsumerStatefulWidget {
  const ConfirmationRow({
    super.key,
    required this.mineDone,
    required this.partnerDone,
    required this.onToggle,
    this.about,
  });

  final bool mineDone;
  final bool partnerDone;

  /// Null where the tick can only be seen.
  final VoidCallback? onToggle;

  /// What is ticked, for screen readers.
  final String? about;

  @override
  ConsumerState<ConfirmationRow> createState() => _ConfirmationRowState();
}

class _ConfirmationRowState extends ConsumerState<ConfirmationRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _together;

  bool get _both => widget.mineDone && widget.partnerDone;

  @override
  void initState() {
    super.initState();
    _together = AnimationController(
        vsync: this, duration: Motion.together, value: _both ? 1 : 0);
  }

  @override
  void didUpdateWidget(ConfirmationRow old) {
    super.didUpdateWidget(old);
    final wereBoth = old.mineDone && old.partnerDone;
    if (_both == wereBoth) return;
    if (!_both) {
      _together.value = 0;
    } else if (!TickerMode.valuesOf(context).enabled) {
      _together.value = 1;
    } else {
      _together.forward(from: 0);
      doubleTap();
    }
  }

  @override
  void dispose() {
    _together.dispose();
    super.dispose();
  }

  void _toggle() {
    lightTap();
    widget.onToggle!();
  }

  @override
  Widget build(BuildContext context) {
    final partner = ref.watch(currentPartnerProvider)?.name ?? 'Partner';
    final about = widget.about == null ? '' : ', ${widget.about}';
    final onToggle = widget.onToggle == null ? null : _toggle;
    return Wrap(
      spacing: 16,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          container: true,
          checked: widget.mineDone,
          label: 'You$about',
          onTap: onToggle,
          excludeSemantics: true,
          child: Pressable(
            onTap: onToggle,
            child: _person('You', widget.mineDone, ring: true),
          ),
        ),
        Semantics(
          container: true,
          label: '$partner$about: ${widget.partnerDone ? 'done' : 'not yet'}',
          excludeSemantics: true,
          child: SizedBox(
              height: 48, child: _person(partner, widget.partnerDone)),
        ),
        if (_both)
          FadeTransition(
            opacity: CurvedAnimation(
                parent: _together, curve: const Interval(0.3, 1)),
            child: Text(
              'Together',
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.tertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _person(String name, bool done, {bool ring = false}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(
            foregroundPainter: ring && !Motion.isReduced(context)
                ? _RingPainter(_together)
                : null,
            child: Tick(done: done),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMd.copyWith(
                color:
                    done ? NeuColors.onSurface : NeuColors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
}

/// One ring that leaves your tick and fades.
class _RingPainter extends CustomPainter {
  _RingPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0 || t == 1) return;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width / 2 * (1 + Curves.easeOut.transform(t) * 0.9),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = NeuColors.tertiary.withValues(alpha: 1 - t),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => false;
}
