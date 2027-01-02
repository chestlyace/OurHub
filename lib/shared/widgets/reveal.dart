import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// Opens and closes [child], which is only built while it can be seen.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.open,
    required this.child,
    this.appears = false,
    this.onClosed,
  });

  final bool open;
  final Widget child;

  /// Opens with a movement even when it is new.
  final bool appears;
  final VoidCallback? onClosed;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.open,
    value: widget.open && !widget.appears ? 1 : 0,
  )..addStatusListener(_onStatus);
  late final _size = CurvedAnimation(
      parent: _controller,
      curve: Motion.curve,
      reverseCurve: Motion.curve.flipped);

  void _onStatus(AnimationStatus status) {
    if (status.isDismissed) {
      widget.onClosed?.call();
      if (mounted) setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = Motion.of(context, Motion.open);
    if (widget.open && _controller.isDismissed) _controller.forward();
  }

  @override
  void didUpdateWidget(Reveal old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    widget.open ? _controller.forward() : _controller.reverse();
  }

  @override
  void dispose() {
    _size.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open && _controller.isDismissed) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _size,
      builder: (context, child) => ClipRect(
        clipper: _RoomForShadows(below: _controller.isCompleted),
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: _size.value,
          child: child,
        ),
      ),
      child: FadeTransition(opacity: _controller, child: widget.child),
    );
  }
}

/// Hides what is not open yet, but not the soft shadows at the sides.
class _RoomForShadows extends CustomClipper<Rect> {
  const _RoomForShadows({required this.below});

  final bool below;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
      -24, -24, size.width + 24, size.height + (below ? 24 : 0));

  @override
  bool shouldReclip(_RoomForShadows old) => old.below != below;
}

/// A list in a page that builds only the rows on screen. Single rows that come
/// or go open and close; anything else just changes.
class SliverItems<T> extends StatefulWidget {
  const SliverItems({
    super.key,
    required this.items,
    required this.idOf,
    required this.itemBuilder,
  });

  final List<T> items;
  final Object Function(T item) idOf;
  final Widget Function(BuildContext context, T item) itemBuilder;

  @override
  State<SliverItems<T>> createState() => _SliverItemsState<T>();
}

/// The same for a few rows inside a card, which are all built.
class ColumnItems<T> extends SliverItems<T> {
  const ColumnItems({
    super.key,
    required super.items,
    required super.idOf,
    required super.itemBuilder,
  });
}

class _Row<T> {
  _Row(this.id, this.item, {this.appears = false});

  final Object id;
  T item;
  bool appears;
  bool leaves = false;
}

class _SliverItemsState<T> extends State<SliverItems<T>> {
  late List<_Row<T>> _rows = [
    for (final item in widget.items) _Row(widget.idOf(item), item)
  ];

  static const _mostMoving = 3;

  @override
  void didUpdateWidget(SliverItems<T> old) {
    super.didUpdateWidget(old);
    final before = {
      for (final row in _rows)
        if (!row.leaves) row.id
    };
    final now = {for (final item in widget.items) widget.idOf(item)};
    final moves = before.isNotEmpty &&
        now.difference(before).length + before.difference(now).length <=
            _mostMoving;
    final next = [
      for (final item in widget.items)
        _Row(widget.idOf(item), item,
            appears: moves && !before.contains(widget.idOf(item)))
    ];
    if (moves || now.isEmpty && before.length <= _mostMoving) {
      // What leaves keeps its place until it has closed.
      for (final (i, row) in _rows.indexed) {
        if (now.contains(row.id)) continue;
        next.insert(i.clamp(0, next.length), row..leaves = true);
      }
    }
    _rows = next;
  }

  void _closed(_Row<T> row) {
    if (mounted) setState(() => _rows.remove(row));
  }

  Widget _build(BuildContext context, _Row<T> row) {
    final appears = row.appears;
    row.appears = false;
    return Reveal(
      key: ValueKey(row.id),
      open: !row.leaves,
      appears: appears,
      onClosed: row.leaves ? () => _closed(row) : null,
      child: widget.itemBuilder(context, row.item),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget is ColumnItems<T>) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final row in _rows) _build(context, row)],
      );
    }
    return SliverList.builder(
      itemCount: _rows.length,
      findChildIndexCallback: (key) {
        final index = _rows.indexWhere((row) => ValueKey(row.id) == key);
        return index == -1 ? null : index;
      },
      itemBuilder: (context, i) => _build(context, _rows[i]),
    );
  }
}
