import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../core/services/push_reminders.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/data/biometrics.dart';
import '../../auth/presentation/recovery_code_screen.dart';
import '../../couples/presentation/change_pin_dialog.dart';
import 'password_dialogs.dart';
import 'widgets/choice_sheet.dart';
import 'widgets/settings_group.dart';

class SecuritySection extends ConsumerWidget {
  const SecuritySection({super.key});

  Future<void> _setBiometrics(
      BuildContext context, WidgetRef ref, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final unlock = ref.read(biometricUnlockProvider.notifier);
    final lock = ref.read(appLockProvider);
    if (!on) return unlock.set(false);
    // So that only someone who knows the PIN can hand it over to a finger.
    if (!lock.pinEntered) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Open Twofold with your PIN once, then turn this on.')));
      return;
    }
    switch (await lock.errand(ref.read(biometricsProvider).check)) {
      case BiometricResult.passed:
        await unlock.set(true);
      case BiometricResult.unavailable:
        messenger.showSnackBar(const SnackBar(
            content: Text("That didn't work. Check your phone's settings.")));
      case BiometricResult.dismissed:
    }
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final push = ref.read(pushRemindersProvider.notifier);
    final notifies = ref.read(pushRemindersProvider) == PushStatus.on;
    final code = await showDialog<String>(
        context: context, builder: (_) => const ChangePasswordDialog());
    if (code == null) return;
    messenger.showSnackBar(const SnackBar(content: Text('Password changed.')));
    // The server forgets every browser of an account whose password changes.
    if (notifies) unawaited(push.load());
    if (context.mounted) await _showRecoveryCode(context, code);
  }

  Future<void> _chooseLockDelay(BuildContext context, WidgetRef ref) async {
    final delay = await chooseOne(
      context,
      title: 'Lock after',
      about: 'How long Twofold can be out of sight before it asks for the PIN. '
          '“Immediately” also asks after you pick a photo.',
      choices: {
        for (final minutes in const [0, 1, 2, 5, 15])
          Duration(minutes: minutes): _delayName(Duration(minutes: minutes)),
      },
      selected: ref.read(lockDelayProvider),
    );
    if (delay != null) await ref.read(lockDelayProvider.notifier).set(delay);
  }

  static String _delayName(Duration delay) => switch (delay.inMinutes) {
        0 => 'Immediately',
        1 => '1 minute',
        final minutes => '$minutes minutes',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SettingsGroup(rows: [
      SettingsRow(
        title: 'Change PIN',
        about: 'You both open Twofold with it',
        onTap: () => changePin(context, ref),
      ),
      if (ref.watch(biometricsAvailableProvider).valueOrNull == true)
        SwitchRow(
          title: 'Unlock with fingerprint or face',
          about: 'Your PIN keeps working',
          value: ref.watch(biometricUnlockProvider).valueOrNull ?? false,
          onChanged: (on) => _setBiometrics(context, ref, on),
        ),
      SettingsRow(
        title: 'Lock after',
        about: _delayName(ref.watch(lockDelayProvider)),
        onTap: () => _chooseLockDelay(context, ref),
      ),
      SettingsRow(
        title: 'Change password',
        about: 'Signs out your other devices',
        onTap: () => _changePassword(context, ref),
      ),
      SettingsRow(
        title: 'New recovery code',
        about: 'The way back in if you forget your password',
        onTap: () => newRecoveryCode(context, ref),
      ),
    ]);
  }
}

/// Shows a new recovery code, after the password.
Future<void> newRecoveryCode(BuildContext context, WidgetRef ref) async {
  final code = await askPassword(
    context,
    title: 'New recovery code',
    text: 'If you have a code already, it stops working.',
    action: 'Show code',
    onPassword: ref.read(authRepositoryProvider).newRecoveryCode,
  );
  if (code == null || !context.mounted) return;
  ref.invalidate(coupleWithUserProvider);
  await _showRecoveryCode(context, code);
}

Future<void> _showRecoveryCode(BuildContext context, String code) {
  final navigator = Navigator.of(context);
  return navigator.push(MaterialPageRoute<void>(
    builder: (_) =>
        RecoveryCodeScreen(code: code, onSaved: () => navigator.pop()),
  ));
}

/// For those who signed up before there were recovery codes.
class NoRecoveryCode extends ConsumerWidget {
  const NoRecoveryCode({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => NeuCard(
        margin: const EdgeInsets.only(bottom: 24),
        borderRadius: 24,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "You have no recovery code yet. It's the only way back in if you "
              'forget your password.',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => newRecoveryCode(context, ref),
              child: const Text('Get a recovery code'),
            ),
          ],
        ),
      );
}
