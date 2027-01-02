import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/theme_choice.dart';
import '../../wallpapers/data/wallpaper_providers.dart';
import '../../wallpapers/presentation/wallpaper_picture.dart';
import 'widgets/settings_group.dart';

class ThemeSection extends ConsumerWidget {
  const ThemeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallpaper = ref.watch(currentWallpaperProvider);
    final chosen = ref.watch(themeChoiceProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(title: 'For both of you', rows: [
          SettingsRow(
            title: 'Wallpaper',
            about: wallpaper == null
                ? 'Plain background'
                : wallpaperName(wallpaper),
            onTap: () => context.push('/settings/theme/wallpaper'),
          ),
        ]),
        SettingsGroup(title: 'Only on this device', rows: [
          for (final choice in ThemeChoice.values)
            ChoiceRow(
              title: choice.label,
              selected: choice == chosen,
              onTap: () => ref.read(themeChoiceProvider.notifier).set(choice),
            ),
        ]),
        Text(
          'You each choose light or dark for yourselves.',
          style:
              AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
        ),
      ],
    );
  }
}
