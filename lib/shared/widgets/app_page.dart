import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/couple_provider.dart';
import '../../features/wallpapers/presentation/wallpaper_backdrop.dart';
import '../theme/app_theme.dart';
import 'avatar.dart';
import 'glass_nav_bar.dart';
import 'neu_button.dart';
import 'pressable.dart';
import 'try_save.dart';

/// From this width of a page on, its two parts are side by side.
const sideBySide = 840.0;

/// The widest a column of text and cards gets.
const columnWidth = 680.0;
const _twoColumnsWidth = 1120.0;

/// A screen with its title on a solid bar, above content that scrolls and can
/// be pulled down to refresh.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    required this.slivers,
    this.onRefresh,
    this.below,
    this.button,
    this.controller,
    this.isTab = true,
    this.right,
    this.onBack,
  });

  final String title;
  final List<Widget> slivers;

  /// A second part: beside [slivers] on wide windows, otherwise below them.
  final List<Widget>? right;
  final Future<void> Function()? onRefresh;

  /// Stays under the title while the rest scrolls.
  final Widget? below;

  /// Floats above the content.
  final Widget? button;
  final ScrollController? controller;

  /// One of the main screens: shows the way to the settings, and leaves room
  /// for the tabs. Others show a way back.
  final bool isTab;

  /// Where Back leads from a page opened by its address, if not home.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final tabsBelow = isTab && media.size.width < wideWindow;
    final bottom = media.padding.bottom + (tabsBelow ? GlassNavBar.height : 0);
    final page = Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(builder: (context, box) {
        final right = this.right;
        final two = right != null && box.maxWidth >= sideBySide;
        final side = max(
            20.0,
            (box.maxWidth - (two ? _twoColumnsWidth : columnWidth)) / 2);
        final parts = two
            ? [
                SliverCrossAxisGroup(slivers: [
                  SliverMainAxisGroup(slivers: slivers),
                  const SliverConstrainedCrossAxis(
                      maxExtent: 32, sliver: SliverToBoxAdapter()),
                  SliverMainAxisGroup(slivers: right),
                ]),
              ]
            : [...slivers, ...?right];
        Widget list = CustomScrollView(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            for (final sliver in parts)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: side),
                sliver: sliver,
              ),
            SliverPadding(
                padding: EdgeInsets.only(
                    bottom: bottom + (button == null ? 24 : 88))),
          ],
        );
        if (onRefresh case final refresh?) {
          list = RefreshIndicator(
            color: NeuColors.primary,
            backgroundColor: NeuColors.surfaceContainerHigh,
            onRefresh: () => trySave(context, refresh),
            child: list,
          );
        }
        return Stack(
          children: [
            Column(
              children: [
                _header(context, side, tabsBelow: tabsBelow),
                Expanded(child: list),
              ],
            ),
            if (button != null)
              Positioned(right: side, bottom: bottom + 24, child: button!),
          ],
        );
      }),
    );
    // The main screens share the one behind the tabs.
    return isTab ? page : WallpaperBackdrop(child: page);
  }

  Widget _header(BuildContext context, double side,
      {required bool tabsBelow}) {
    return Container(
      color: NeuColors.background,
      padding: EdgeInsets.fromLTRB(
          isTab ? side : 8, MediaQuery.paddingOf(context).top + 8, side, 8),
      child: Column(
        children: [
          Row(
            children: [
              if (!isTab)
                BackButton(
                  color: NeuColors.onSurface,
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : (onBack ?? () => context.go('/home'))(),
                ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: (isTab
                              ? AppTextStyles.headlineLg
                              : AppTextStyles.headlineLgMobile)
                          .copyWith(color: NeuColors.onSurface),
                    ),
                  ),
                ),
              ),
              // On wide windows it is beside the tabs.
              if (tabsBelow) const MyPicture(),
            ],
          ),
          if (below != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: below),
        ],
      ),
    );
  }
}

/// Your own picture, which opens the settings.
class MyPicture extends ConsumerWidget {
  const MyPicture({super.key, this.inBar = false});

  final bool inBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    return Padding(
      padding: EdgeInsets.only(left: inBar ? 0 : 8),
      child: Tooltip(
        message: 'Settings',
        excludeFromSemantics: true,
        child: Pressable(
          label: 'Settings',
          radius: 24,
          onTap: () => context.push('/settings'),
          child: Avatar(
              name: me?.name, color: me?.favoriteColor, photo: me?.photo),
        ),
      ),
    );
  }
}

/// The round "+" above a list.
class FloatingAdd extends StatelessWidget {
  const FloatingAdd({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => NeuButton(
        label: label,
        onTap: onTap,
        size: 56,
        color: NeuColors.primary,
        child: Icon(Icons.add, color: NeuColors.onPrimary, size: 28),
      );
}

/// The title of a part of a page.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing = const []});

  final String text;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  text,
                  style: AppTextStyles.headlineMd
                      .copyWith(color: NeuColors.onSurface),
                ),
              ),
            ),
            for (final widget in trailing)
              Padding(padding: const EdgeInsets.only(left: 12), child: widget),
          ],
        ),
      );
}
