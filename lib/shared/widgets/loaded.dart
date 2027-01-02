import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'neu_card.dart';
import 'neu_well.dart';
import 'pressable.dart';

/// The shapes of lines of text that are still loading. They stand still.
class SkeletonLines extends StatelessWidget {
  const SkeletonLines({super.key, required this.count, this.gap = 16});

  final int count;
  final double gap;

  static const height = 12.0;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: gap,
          children: [
            for (var i = 0; i < count; i++)
              FractionallySizedBox(
                widthFactor: const [0.5, 0.85, 0.7][i % 3],
                alignment: Alignment.centerLeft,
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: NeuColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// The shape of a card that is still loading. It stands still.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.height = 104});

  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: NeuCard(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          height: height - 40,
          width: double.infinity,
          child: ClipRect(
            child: OverflowBox(
              maxHeight: double.infinity,
              alignment: Alignment.topLeft,
              child: SkeletonLines(count: ((height - 40) / 28).ceil()),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades in once, when it is first built.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
        tween: Tween<double>(begin: 0, end: 1),
        duration: Motion.fade,
        builder: (context, opacity, child) =>
            Opacity(opacity: opacity, child: child),
        child: child,
      );
}

/// The parts of a page that need [value]: the shapes of what is coming while
/// it loads, and a way to try again when it can't.
class SliverLoaded<T> extends StatefulWidget {
  const SliverLoaded({
    super.key,
    required this.value,
    required this.builder,
    required this.onRetry,
    required this.failed,
    this.skeletons = const [SkeletonCard(), SkeletonCard()],
  });

  final AsyncValue<T> value;

  /// A sliver.
  final Widget Function(BuildContext context, T value) builder;
  final VoidCallback onRetry;

  /// Such as "Couldn't load your events".
  final String failed;
  final List<Widget> skeletons;

  @override
  State<SliverLoaded<T>> createState() => _SliverLoadedState<T>();
}

class _SliverLoadedState<T> extends State<SliverLoaded<T>> {
  /// What was there at once doesn't fade in.
  late bool _shown = widget.value.hasValue;

  /// Stays while something more is loading.
  AsyncValue<T>? _last;

  @override
  void didUpdateWidget(SliverLoaded<T> old) {
    super.didUpdateWidget(old);
    if (!_shown && widget.value.hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _shown = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value.hasValue || widget.value.hasError
        ? widget.value
        : _last ?? widget.value;
    if (value.hasValue) {
      _last = value;
      return SliverAnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: Motion.fade,
        sliver: widget.builder(context, value.requireValue),
      );
    }
    if (value.hasError) {
      return SliverToBoxAdapter(
        child: NeuCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(
                '${widget.failed}.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMd
                    .copyWith(color: NeuColors.onSurfaceVariant),
              ),
              TextButton(
                  onPressed: widget.onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    return SliverList.separated(
      itemCount: widget.skeletons.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => i == 0
          ? Semantics(label: 'Loading', child: widget.skeletons[i])
          : widget.skeletons[i],
    );
  }
}

/// What a list says while it has nothing in it, with a way to begin.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return NeuWell(
      borderRadius: 24,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Column(
        children: [
          Icon(icon,
              size: 40,
              color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMd
                  .copyWith(color: NeuColors.onSurfaceVariant),
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 4),
            TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}

/// The quiet "+ Something" beside a heading.
class AddButton extends StatelessWidget {
  const AddButton(
      {super.key, required this.label, required this.onTap, this.name});

  final String label;

  /// For screen readers, when [label] alone doesn't say what is added.
  final String? name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        label: name,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add, size: 18, color: NeuColors.primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
}
