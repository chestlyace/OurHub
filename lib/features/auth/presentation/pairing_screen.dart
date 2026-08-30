import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import 'pairing_actions_card.dart';

class PairingScreen extends StatelessWidget {
  const PairingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text(
                'Set up pairing',
                style: TextStyle(
                  color: NeuColors.onBackground,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Choose how you want to connect with your partner.',
                style: TextStyle(
                  color: NeuColors.onSurfaceVariant,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 32),
              PairingActionsCard(
                onCreatePartnerCode: () => context.go('/onboarding/create'),
                onEnterPairingCode: () => context.go('/onboarding/join'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
