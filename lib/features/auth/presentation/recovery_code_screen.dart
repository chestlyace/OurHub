import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import 'widgets/auth_page.dart';
import 'widgets/code_card.dart';

/// Shows a recovery code, the only time that anyone can see it. There is no way
/// on without saying that it was kept.
class RecoveryCodeScreen extends StatefulWidget {
  const RecoveryCodeScreen({
    super.key,
    required this.code,
    required this.onSaved,
  });

  final String code;
  final VoidCallback onSaved;

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  bool _saved = false;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AuthPage(
        title: 'Keep this code',
        text: "If you forget your password, it's the only way back in, because "
            "Twofold doesn't send emails. Keep it somewhere safe: you won't "
            'see it again.',
        children: [
          CodeCard(
            code: widget.code,
            message: 'My Twofold recovery code: ${widget.code}',
            copied: 'Recovery code copied',
          ),
          const SizedBox(height: 24),
          CheckboxListTile(
            value: _saved,
            onChanged: (saved) => setState(() => _saved = saved!),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              "I've saved it",
              style:
                  AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
            ),
          ),
          const SizedBox(height: 16),
          MainButton(
              label: 'Continue', onTap: _saved ? widget.onSaved : null),
        ],
      ),
    );
  }
}
