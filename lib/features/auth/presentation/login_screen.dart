import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_message.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../shared/widgets/neu_button.dart';
import '../data/auth_repository.dart';
import '../domain/models.dart';
import 'reset_password_screen.dart';
import 'widgets/auth_page.dart';
import 'widgets/fields.dart';

/// Signs in with what [request] answers. A new recovery code is set first: the
/// auth gate shows it before anything else.
Future<void> startSession(
    WidgetRef ref, Future<TokenResponse> Function() request) async {
  final code = ref.read(newRecoveryCodeProvider.notifier);
  final auth = ref.read(authStateProvider.notifier);
  final session = await request();
  TextInput.finishAutofillContext();
  code.state = session.recoveryCode;
  await auth.refresh();
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> with FormSending {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isNew = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() {
    final repo = ref.read(authRepositoryProvider);
    final (email, password) = (_email.text, _password.text);
    return send(
      () => startSession(
          ref,
          () => _isNew
              ? repo.register(email, password)
              : repo.login(email, password)),
      problem: emailProblem(email) ??
          (_isNew
              ? PasswordField.problem(password)
              : password.isEmpty
                  ? 'Enter your password.'
                  : null),
      explain: (error) => switch (error) {
        DioException(response: Response(statusCode: 401)) =>
          "That email and password don't match.",
        DioException(response: Response(statusCode: 409)) =>
          'This email already has an account. Sign in instead.',
        _ => errorMessage(error),
      },
    );
  }

  void _switch() => setState(() {
        _isNew = !_isNew;
        error = null;
      });

  void _forgot() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ResetPasswordScreen(email: _email.text)));

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: _isNew ? 'Create account' : 'Welcome back',
      children: [
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmailField(controller: _email),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                isNew: _isNew,
                onDone: _submit,
              ),
            ],
          ),
        ),
        FormError(error),
        MainButton(
          label: _isNew ? 'Create account' : 'Sign in',
          busy: busy,
          onTap: _submit,
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: busy ? null : _switch,
          child: Text(
            _isNew ? 'I have an account' : "I'm new here",
            textAlign: TextAlign.center,
          ),
        ),
        if (!_isNew)
          TextButton(
            onPressed: busy ? null : _forgot,
            child: const Text('Forgot password?'),
          ),
      ],
    );
  }
}
