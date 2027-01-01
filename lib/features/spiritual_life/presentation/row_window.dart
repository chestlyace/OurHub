import 'dart:math';

import 'package:flutter/material.dart';

import '../../../shared/theme/motion.dart';
import 'small_parts.dart';

/// A few rows of a long list, with buttons for the ones before and after.
class RowWindow extends StatefulWidget {
  const RowWindow({
    super.key,
    required this.count,
    required this.itemBuilder,
    this.from = 0,
    required this.shown,
    this.comesIntoView = false,
  });

  final int count;
  final Widget Function(int index) itemBuilder;

  /// The first row, and how many follow, until the user asks for more.
  final int from;
  final int shown;

  /// Scrolls the page to here once it has opened.
  final bool comesIntoView;

  @override
  State<RowWindow> createState() => _RowWindowState();
}

class _RowWindowState extends State<RowWindow> {
  static const _more = 10;

  late int _from = widget.from;
  late int _to = _from + widget.shown;

  @override
  void initState() {
    super.initState();
    if (widget.comesIntoView) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _comeIntoView());
    }
  }

  Future<void> _comeIntoView() async {
    await Future<void>.delayed(Motion.of(context, Motion.open));
    if (!mounted) return;
    await Scrollable.ensureVisible(
      context,
      alignment: 0.1,
      duration: Motion.of(context, Motion.settle),
      curve: Motion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final to = min(_to, widget.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_from > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: QuietButton(
              'Show earlier',
              icon: Icons.keyboard_arrow_up,
              onTap: () => setState(() => _from = max(0, _from - _more)),
            ),
          ),
        for (var i = _from; i < to; i++) widget.itemBuilder(i),
        if (to < widget.count)
          Align(
            alignment: Alignment.centerLeft,
            child: QuietButton(
              'Show more',
              icon: Icons.keyboard_arrow_down,
              onTap: () => setState(() => _to += _more),
            ),
          ),
      ],
    );
  }
}
