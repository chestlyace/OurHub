import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/error_message.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../data/couple_repository.dart';
import 'widgets/auth_page.dart';
import 'widgets/fields.dart';

class JoinCoupleScreen extends ConsumerStatefulWidget {
  const JoinCoupleScreen({super.key});

  @override
  ConsumerState<JoinCoupleScreen> createState() => _JoinCoupleScreenState();
}

class _JoinCoupleScreenState extends ConsumerState<JoinCoupleScreen>
    with FormSending {
  final _name = TextEditingController();
  final _code = TextEditingController();

  static const _codeLength = 6;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() => send(
        () async {
          await ref.read(coupleRepositoryProvider).join(
                inviteCode: _code.text,
                name: _name.text.trim(),
              );
          if (!mounted) return;
          ref.invalidate(coupleWithUserProvider);
          context.go('/pin-lock');
        },
        problem: _name.text.trim().isEmpty
            ? 'Enter your name.'
            : _code.text.length != _codeLength
                ? 'An invite code has $_codeLength letters and digits.'
                : null,
        explain: (error) => switch (error) {
          DioException(response: Response(statusCode: 404)) =>
            'No couple has this invite code. Check it with your partner.',
          _ => errorMessage(error),
        },
      );

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Join your partner',
      text: 'They find the invite code in their settings.',
      onBack: () => context.go('/pairing'),
      children: [
        NameField(controller: _name),
        const SizedBox(height: 16),
        TextField(
          controller: _code,
          style: AppTextStyles.headlineLgMobile.copyWith(letterSpacing: 6),
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [
            // Codes are pasted with spaces, or typed in small letters.
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(_codeLength),
            TextInputFormatter.withFunction((_, typed) =>
                typed.copyWith(text: typed.text.toUpperCase())),
          ],
          onSubmitted: (_) => _join(),
          decoration: fieldDecoration('Invite code'),
        ),
        FormError(error),
        MainButton(label: 'Join', busy: busy, onTap: _join),
      ],
    );
  }
}
