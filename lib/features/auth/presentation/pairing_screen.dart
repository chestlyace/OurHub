import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import 'sign_out.dart';
import 'widgets/auth_page.dart';

/// For someone who is signed in but not part of a couple yet.
class PairingScreen extends ConsumerWidget {
  const PairingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AuthPage(
      title: 'You and your partner',
      text: 'One of you creates your couple and gets an invite code. '
          'The other one joins with it.',
      children: [
        MainButton(
          label: 'Create our couple',
          onTap: () => context.go('/onboarding/create'),
        ),
        const SizedBox(height: 16),
        NeuPillButton(
          onTap: () => context.go('/onboarding/join'),
          child: Text(
            'I have an invite code',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => logOut(context, ref),
          child: const Text('Log out'),
        ),
      ],
    );
  }
}
