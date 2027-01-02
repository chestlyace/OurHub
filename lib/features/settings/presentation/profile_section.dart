import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/pressable.dart';
import '../../auth/domain/models.dart';
import '../../auth/presentation/widgets/code_card.dart';
import 'edit_profile_sheet.dart';
import 'widgets/settings_group.dart';

/// The two people, or the way in for the second one.
class ProfileSection extends StatelessWidget {
  const ProfileSection(this.data, {super.key});

  final CoupleWithUser data;

  @override
  Widget build(BuildContext context) {
    final partner = data.partner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(title: 'You', rows: [
          _Person(
            data.user,
            trailing: NeuPillButton(
              onTap: () => EditProfileSheet.show(context, data),
              label: 'Edit your profile',
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Text(
                'Edit',
                style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.primary, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ]),
        SettingsGroup(title: 'Your partner', rows: [
          if (partner != null)
            _Person(partner)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    "Your partner hasn't joined yet. Send them this invite "
                    'code.',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  InviteCode(data.couple.inviteCode),
                ],
              ),
            ),
        ]),
      ],
    );
  }
}

class _Person extends StatelessWidget {
  const _Person(this.user, {this.trailing});

  final OurUser user;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = colorName(user.favoriteColor);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: () => context.push('/people/${user.id}'),
              child: Row(
                children: [
                  Avatar(
                      name: user.name,
                      color: user.favoriteColor,
                      photo: user.photo,
                      radius: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: AppTextStyles.headlineSm
                              .copyWith(color: NeuColors.onSurface),
                        ),
                        if (user.about case final about?)
                          Text(
                            about,
                            style: AppTextStyles.bodyMd
                                .copyWith(color: NeuColors.onSurfaceVariant),
                          ),
                        if (color != null) ...[
                          const SizedBox(height: 6),
                          Semantics(
                            label: color,
                            child: Container(
                              width: 32,
                              height: 12,
                              decoration: BoxDecoration(
                                color: favoriteColor(user.favoriteColor),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
