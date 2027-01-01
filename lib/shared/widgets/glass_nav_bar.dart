import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

/// From this width on, the tabs are at the side instead of at the bottom.
const wideWindow = 600.0;

/// The five tabs: a floating bar at the bottom, or a slim one at the side.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
    this.unread = 0,
    this.axis = Axis.horizontal,
  });

  /// What the floating bar covers at the bottom of a screen.
  static const height = 80.0;

  final int selectedIndex;
  final ValueChanged<int> onTap;

  /// Shown on the first tab.
  final int unread;
  final Axis axis;

  static const _items = <_NavItem>[
    _NavItem(Icons.auto_stories, 'Journal'),
    _NavItem(Icons.military_tech, 'Goals'),
    _NavItem(Icons.calendar_today, 'Calendar'),
    _NavItem(Icons.volunteer_activism, 'Spiritual'),
    _NavItem(Icons.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final horizontal = axis == Axis.horizontal;
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          constraints: BoxConstraints(maxWidth: horizontal ? 400 : 64),
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          decoration: BoxDecoration(
            color: NeuColors.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),
          child: Flex(
            direction: axis,
            mainAxisSize: horizontal ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (final (i, item) in _items.indexed)
                Padding(
                  padding:
                      EdgeInsets.symmetric(vertical: horizontal ? 0 : 4),
                  child: _buildItem(item, i),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItem(_NavItem item, int index) {
    final active = index == selectedIndex;
    final count = index == 0 ? unread : 0;
    return Semantics(
      button: true,
      selected: active,
      label: count == 0 ? item.label : '${item.label}, $count unread',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onTap(index),
        behavior: HitTestBehavior.opaque,
        child: Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? '99+' : '$count'),
          backgroundColor: NeuColors.primary,
          textColor: NeuColors.onPrimary,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 48,
            height: 48,
            decoration: active
                ? BoxDecoration(
                    color: NeuColors.primaryContainer,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: NeuColors.shadowDark.withValues(alpha: 0.3),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  )
                : const BoxDecoration(shape: BoxShape.circle),
            child: Icon(
              item.icon,
              color: active
                  ? NeuColors.onPrimaryContainer
                  : NeuColors.onSurfaceVariant,
              size: 24,
              fill: active ? 1 : 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.icon, this.label);
  final IconData icon;
  final String label;
}
