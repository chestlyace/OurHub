import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';

class PairingActionsCard extends StatelessWidget {
  const PairingActionsCard({
    super.key,
    required this.onCreatePartnerCode,
    required this.onEnterPairingCode,
  });

  final VoidCallback onCreatePartnerCode;
  final VoidCallback onEnterPairingCode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: NeuColors.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: NeuColors.surfaceVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Pair your account',
            style: TextStyle(
              color: NeuColors.onBackground,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create a partner code for your couple or enter one you already received.',
            style: TextStyle(
              color: NeuColors.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onCreatePartnerCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: NeuColors.primary,
                foregroundColor: NeuColors.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text('Create partner code'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onEnterPairingCode,
              style: OutlinedButton.styleFrom(
                foregroundColor: NeuColors.primary,
                side: BorderSide(color: NeuColors.primary),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text('Enter pairing code'),
            ),
          ),
        ],
      ),
    );
  }
}
