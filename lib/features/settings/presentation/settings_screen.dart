import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/loaded.dart';
import '../../auth/domain/models.dart';
import 'account_section.dart';
import 'notifications_section.dart';
import 'profile_section.dart';
import 'security_section.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      isTab: false,
      title: 'Settings',
      slivers: [
        SliverLoaded<CoupleWithUser?>(
          value: ref.watch(coupleWithUserProvider),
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
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!data.hasRecoveryCode) const NoRecoveryCode(),
                      ProfileSection(data),
                      const NotificationsSection(),
                      const SecuritySection(),
                      AccountSection(partner: data.partner?.name),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
