import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/try_save.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/data/couple_repository.dart';
import '../../auth/presentation/sign_out.dart';
import '../../auth/presentation/widgets/code_card.dart' show shareProvider;
import '../../../shared/widgets/confirm.dart';
import 'password_dialogs.dart';
import 'widgets/settings_group.dart';

class LogOutButton extends ConsumerWidget {
  const LogOutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => NeuPillButton(
        onTap: () => logOut(context, ref),
        child: Text(
          'Log out',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
        ),
      );
}

/// Taking the data along, and the ways out.
class AccountSection extends ConsumerStatefulWidget {
  const AccountSection({super.key, required this.partner});

  /// Null while nobody has joined.
  final String? partner;

  @override
  ConsumerState<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends ConsumerState<AccountSection> {
  bool _downloading = false;

  Future<void> _download() async {
    setState(() => _downloading = true);
    await trySave(context, () async {
      final data = await ref.read(authRepositoryProvider).exportData();
      if (!mounted) return;
      final text = const JsonEncoder.withIndent('  ').convert(data);
      await ref.read(shareProvider)(ShareParams(
        files: [
          XFile.fromData(utf8.encode(text), mimeType: 'application/json')
        ],
        fileNameOverrides: ['twofold-data.json'],
      ));
    });
    if (mounted) setState(() => _downloading = false);
  }

  Future<void> _leave() async {
    final partner = widget.partner;
    final agreed = await confirm(
      context,
      title: 'Leave couple?',
      text: partner == null
          ? 'Everything you wrote here is deleted for good. Your account stays.'
          : 'Everything you two wrote stays with $partner, and you no longer '
              'see it. To come back, you need a new invite code from $partner.',
      action: 'Leave',
      dangerous: true,
    );
    if (!agreed || !mounted) return;
    if (!await trySave(
        context, ref.read(coupleRepositoryProvider).leaveCouple)) {
      return;
    }
    if (!mounted) return;
    await forgetCouple(ref);
    if (!mounted) return;
    ref.invalidate(coupleWithUserProvider);
    context.go('/');
  }

  Future<void> _deleteAccount() async {
    final partner = widget.partner;
    final repo = ref.read(authRepositoryProvider);
    final deleted = await askPassword(
      context,
      title: 'Delete account?',
      text: partner == null
          ? 'Your account and everything you wrote are deleted for good.'
          : 'Your account and your answers to the daily questions are deleted '
              'for good. Your messages, notes and events stay with $partner, '
              'who sees “Deleted user” instead of your name.',
      action: 'Delete account',
      dangerous: true,
      onPassword: (password) async {
        await repo.deleteAccount(password);
        return true;
      },
    );
    if (deleted == true && mounted) await signOut(ref);
  }

  @override
  Widget build(BuildContext context) {
    final quiet =
        TextButton.styleFrom(foregroundColor: NeuColors.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(title: 'Your data', rows: [
          SettingsRow(
            title: _downloading ? 'Downloading…' : 'Download your data',
            about: 'Everything you two wrote, as one file. Photos and voice '
                'notes are only listed in it.',
            onTap: _downloading ? null : _download,
          ),
        ]),
        TextButton(
          style: quiet,
          onPressed: _leave,
          child: const Text('Leave couple'),
        ),
        TextButton(
          style: quiet,
          onPressed: _deleteAccount,
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
