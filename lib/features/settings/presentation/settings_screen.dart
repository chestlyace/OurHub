import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/loaded.dart';
import '../../auth/domain/models.dart';
import 'account_section.dart';
import 'profile_section.dart';
import 'security_section.dart';
import 'settings_category.dart';
import 'widgets/settings_group.dart';

/// The menu, or one [category] of it. Wide windows show both side by side.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.category});

  final SettingsCategory? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= sideBySide;
    final chosen = category ?? (wide ? SettingsCategory.values.first : null);
    final couple = ref.watch(coupleWithUserProvider);

    Widget loaded(Widget Function(CoupleWithUser data) builder) =>
        SliverLoaded<CoupleWithUser?>(
          value: couple,
          onRetry: () => ref.invalidate(coupleWithUserProvider),
          failed: "Couldn't load your settings",
          builder: (_, data) => SliverToBoxAdapter(
            child: data == null
                ? EmptyState(
                    icon: Icons.favorite_outline,
                    text: 'You are not part of a couple.',
                    action: 'Create or join one',
                    onAction: () {
                      ref.read(appLockProvider).signedOut();
                      context.go('/');
                    },
                  )
                : builder(data),
          ),
        );

    return AppPage(
      isTab: false,
      title: wide || chosen == null ? 'Settings' : chosen.title,
      onBack: wide || chosen == null ? null : () => context.go('/settings'),
      slivers: [
        if (wide || chosen == null)
          loaded((data) => _Menu(data, chosen: chosen))
        else
          loaded(chosen.section),
      ],
      right: wide && chosen != null && couple.valueOrNull != null
          ? [
              SliverToBoxAdapter(
                // Nothing of one category is kept for the next.
                key: ValueKey(chosen),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(chosen.title),
                    chosen.section(couple.valueOrNull!),
                  ],
                ),
              ),
            ]
          : null,
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu(this.data, {required this.chosen});

  final CoupleWithUser data;

  /// Shown beside the menu. Null while the menu is the whole page.
  final SettingsCategory? chosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!data.hasRecoveryCode) const NoRecoveryCode(),
          ProfileSection(data),
          SettingsGroup(rows: [
            for (final category in SettingsCategory.values)
              SettingsRow(
                icon: category.icon,
                title: category.title,
                about: category.about(ref),
                selected: chosen == null ? null : category == chosen,
                // Beside the menu, Back leaves the settings in one step.
                onTap: () => chosen == null
                    ? context.push(category.location)
                    : context.replace(category.location),
              ),
          ]),
          const LogOutButton(),
        ],
      );
}
