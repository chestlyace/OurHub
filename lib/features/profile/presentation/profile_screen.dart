import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/pressable.dart';
import '../../auth/domain/models.dart';
import '../../journal/presentation/widgets/photo_viewer.dart';
import '../../settings/presentation/edit_profile_sheet.dart';

/// One of the two: their photo, name and what they wrote about themselves.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.id});

  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final couple = ref.watch(coupleWithUserProvider);
    final data = couple.valueOrNull;
    final person = [data?.user, data?.partner]
        .where((person) => person != null && person.id == id)
        .firstOrNull;
    return AppPage(
      title: 'Profile',
      isTab: false,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: switch (person) {
              final person? => _Profile(person,
                  onEdit: person.id == data!.user.id
                      ? () => EditProfileSheet.show(context, data)
                      : null),
              _ when couple.isLoading => const SizedBox.shrink(),
              _ => Text(
                  'This profile isn’t here anymore.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant),
                ),
            },
          ),
        ),
      ],
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile(this.person, {this.onEdit});

  final OurUser person;

  /// Only on your own.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final avatar = Avatar(
        name: person.name,
        color: person.favoriteColor,
        photo: person.photo,
        radius: 80);
    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          if (person.photo case final photo?)
            Pressable(
              label: 'Photo of ${person.name}',
              radius: 80,
              onTap: () => PhotoViewer.show(context,
                  photos: [photo], initialIndex: 0),
              child: avatar,
            )
          else
            avatar,
          const SizedBox(height: 16),
          Text(
            person.name,
            textAlign: TextAlign.center,
            style:
                AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
          ),
          if (person.about ??
                  (onEdit == null ? null : 'Say something about yourself.')
              case final about?) ...[
            const SizedBox(height: 8),
            Text(
              about,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyLg.copyWith(
                  color: person.about == null
                      ? NeuColors.onSurfaceVariant
                      : NeuColors.onSurface),
            ),
          ],
          if (onEdit case final edit?) ...[
            const SizedBox(height: 20),
            NeuPillButton(
              onTap: edit,
              label: 'Edit your profile',
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Text(
                'Edit',
                style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.primary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
