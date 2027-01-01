import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../../core/providers/navigation.dart';
import '../theme/motion.dart';
import 'app_page.dart';

/// From this width on, the tabs are at the side instead of at the bottom.
const wideWindow = 600.0;

/// The tabs: a floating bar at the bottom that names the open one, or one at
/// the side that names them all, with the way to the settings.
class GlassNavBar extends ConsumerWidget {
  const GlassNavBar({
    super.key,
    required this.selected,
    required this.onTap,
    this.unread = 0,
    this.axis = Axis.horizontal,
  });

  /// What the floating bar covers at the bottom of a screen.
  static const height = 80.0;

  final HomeTab selected;
  final ValueChanged<HomeTab> onTap;

  /// Of the messages.
  final int unread;
  final Axis axis;

  static const _items = {
    HomeTab.today: (Icons.wb_sunny_outlined, 'Today'),
    HomeTab.journal: (Icons.auto_stories, 'Journal'),
    HomeTab.notes: (Icons.edit_note, 'Notes'),
    HomeTab.calendar: (Icons.calendar_today, 'Calendar'),
    HomeTab.spiritual: (Icons.volunteer_activism, 'Spiritual'),
  };

  static const _itemHeight = 48.0;
  static const _sideItemHeight = 60.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final horizontal = axis == Axis.horizontal;
    final count = _items.length;
    final place = selected.index / (count - 1) * 2 - 1;
    final items = [
      for (final MapEntry(key: tab, value: (icon, label)) in _items.entries)
        _buildItem(tab, icon, label, named: !horizontal || tab == selected),
    ];
    final tabs = SizedBox(
      width: horizontal ? null : 72,
      height: horizontal ? _itemHeight : _sideItemHeight * count,
      child: Stack(
        children: [
          AnimatedAlign(
            duration: Motion.of(context, Motion.tab),
            curve: Motion.curve,
            alignment:
                horizontal ? Alignment(place, 0) : Alignment(0, place),
            child: FractionallySizedBox(
              widthFactor: horizontal ? 1 / count : 1,
              heightFactor: horizontal ? 1 : 1 / count,
              child: Padding(
                padding: horizontal
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(vertical: 2),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: NeuColors.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: NeuColors.shadowDark.withValues(alpha: 0.3),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Flex(
            direction: axis,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final item in items) Expanded(child: item)],
          ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          constraints: BoxConstraints(maxWidth: horizontal ? 420 : 88),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: NeuColors.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),
          child: horizontal
              ? tabs
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    tabs,
                    const SizedBox(height: 12),
                    const MyPicture(inBar: true),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildItem(HomeTab tab, IconData icon, String label,
      {required bool named}) {
    final active = tab == selected;
    final count = tab == HomeTab.journal ? unread : 0;
    final color =
        active ? NeuColors.onPrimaryContainer : NeuColors.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: active,
      label: count == 0 ? label : '$label, $count unread',
      onTap: () => onTap(tab),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onTap(tab),
        borderRadius: BorderRadius.circular(20),
        // The highlight moves; nothing else does.
        splashFactory: NoSplash.splashFactory,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: count > 0,
              label: Text(count > 99 ? '99+' : '$count'),
              backgroundColor: NeuColors.primary,
              textColor: NeuColors.onPrimary,
              child: Icon(icon, color: color, size: 22),
            ),
            if (named)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textScaler: TextScaler.noScaling,
                    style: AppTextStyles.labelCaps.copyWith(
                      color: color,
                      fontSize: 11,
                      height: 14 / 11,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
