import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/push_reminders.dart';
import '../../auth/domain/models.dart';
import '../../wallpapers/data/wallpaper_providers.dart';
import '../../wallpapers/domain/wallpapers.dart';
import 'account_section.dart';
import 'notifications_section.dart';
import 'security_section.dart';
import 'theme_section.dart';

enum SettingsCategory {
  theme('Theme', Icons.palette_outlined),
  notifications('Notifications', Icons.notifications_outlined),
  security('Security', Icons.lock_outline),
  account('Account', Icons.person_outline);

  const SettingsCategory(this.title, this.icon);

  final String title;
  final IconData icon;

  String get location => '/settings/$name';

  static SettingsCategory? named(String? name) => values.asNameMap()[name];

  /// What it is set to, in a few words.
  String about(WidgetRef ref) => switch (this) {
        theme => switch (ref.watch(wallpapersProvider).valueOrNull) {
            null || Wallpapers(currentId: null) => 'Plain background',
            Wallpapers(every: WallpaperEvery.daily) =>
              'Wallpaper changes daily',
            Wallpapers(every: WallpaperEvery.weekly) =>
              'Wallpaper changes weekly',
            _ => 'One wallpaper',
          },
        notifications => switch (ref.watch(pushRemindersProvider)) {
            PushStatus.on => 'On for this device',
            PushStatus.hidden => 'Messages and reminders',
            _ => 'Off for this device',
          },
        security => 'PIN, password, recovery code',
        account => 'Your data, leaving',
      };

  Widget section(CoupleWithUser data) => switch (this) {
        theme => const ThemeSection(),
        notifications => const NotificationsSection(),
        security => const SecuritySection(),
        account => AccountSection(partner: data.partner?.name),
      };
}
