import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/neu_button.dart';
import '../data/auth_repository.dart';
import 'login_screen.dart';
import 'widgets/auth_page.dart';
import 'widgets/fields.dart';

/// Chooses a new password with the recovery code, and signs in.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen>
    with FormSending {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final repo = ref.read(authRepositoryProvider);
    final done = await send(
      () => startSession(
          ref,
          () => repo.resetPassword(
                email: _email.text,
                recoveryCode: _code.text,
                password: _password.text,
              )),
      problem: emailProblem(_email.text) ??
          (_code.text.trim().isEmpty ? 'Enter your recovery code.' : null) ??
          PasswordField.problem(_password.text),
    );
    if (done && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Choose a new password',
      text: 'You need the recovery code that you got when you signed up. '
          'Other devices will be signed out.',
      onBack: () => Navigator.of(context).pop(),
      children: [
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmailField(controller: _email),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration: fieldDecoration('Recovery code',
                    help: '16 letters and digits'),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                label: 'New password',
                isNew: true,
                onDone: _submit,
              ),
            ],
          ),
        ),
        FormError(error),
        MainButton(label: 'Save and sign in', busy: busy, onTap: _submit),
      ],
    );
  }
}
