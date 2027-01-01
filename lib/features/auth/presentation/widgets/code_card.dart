import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../routing/app_lock.dart';
import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/neu_button.dart';
import '../../../../shared/widgets/neu_well.dart';

/// Hands something to another app.
final shareProvider = Provider<Future<void> Function(ShareParams)>(
    (ref) => (what) => ref
        .read(appLockProvider)
        .errand(() => SharePlus.instance.share(what)));

/// A code to pass on or keep, in big letters.
class CodeCard extends ConsumerWidget {
  const CodeCard({
    super.key,
    required this.code,
    required this.message,
    required this.copied,
  });

  final String code;

  /// What is shared: [code] in a sentence.
  final String message;

  /// Such as "Invite code copied".
  final String copied;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(shareProvider)(
          ShareParams(text: message, mailToFallbackEnabled: false));
    } catch (_) {
      // Not every browser can share.
      if (context.mounted) await _copy(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget button(IconData icon, String label, VoidCallback onTap) =>
        NeuPillButton(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: NeuColors.primary),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.primary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NeuWell(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: SelectionArea(
            child: Text(
              code,
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineLg
                  .copyWith(color: NeuColors.onSurface, letterSpacing: 3),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            button(Icons.ios_share, 'Share', () => _share(context, ref)),
            button(Icons.copy, 'Copy', () => _copy(context)),
          ],
        ),
      ],
    );
  }
}

/// The code that lets the partner in.
class InviteCode extends StatelessWidget {
  const InviteCode(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) => CodeCard(
        code: code,
        message: 'Join me on Twofold. Create an account there and enter this '
            'invite code: $code',
        copied: 'Invite code copied',
      );
}
