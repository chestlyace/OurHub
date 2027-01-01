import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import '../../../shared/widgets/confirm.dart';
import '../../auth/presentation/widgets/fields.dart';

/// Asks for the password and hands it to [onPassword], whose answer it returns.
/// Null if the user changed their mind.
Future<T?> askPassword<T extends Object>(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  required Future<T> Function(String password) onPassword,
  bool dangerous = false,
}) =>
    showDialog<T>(
      context: context,
      builder: (_) => _PasswordDialog<T>(
        title: title,
        text: text,
        action: action,
        onPassword: onPassword,
        dangerous: dangerous,
      ),
    );

class _PasswordDialog<T extends Object> extends ConsumerStatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.text,
    required this.action,
    required this.onPassword,
    required this.dangerous,
  });

  final String title;
  final String text;
  final String action;
  final Future<T> Function(String password) onPassword;
  final bool dangerous;

  @override
  ConsumerState<_PasswordDialog<T>> createState() => _PasswordDialogState<T>();
}

class _PasswordDialogState<T extends Object>
    extends ConsumerState<_PasswordDialog<T>> with FormSending {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    late T answer;
    final done = await send(
      () async => answer = await widget.onPassword(_password.text),
      problem: _password.text.isEmpty ? 'Enter your password.' : null,
    );
    if (done && mounted) Navigator.of(context).pop(answer);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.text),
            const SizedBox(height: 16),
            PasswordField(
              controller: _password,
              label: 'Your password',
              // What can't be undone isn't sent by the keyboard.
              onDone: widget.dangerous ? null : _submit,
            ),
            FormError(error),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: widget.dangerous ? dangerousStyle : null,
            onPressed: busy ? null : _submit,
            child: Text(widget.action),
          ),
        ],
      );
}

/// Pops with the new recovery code once the password has changed.
class ChangePasswordDialog extends ConsumerStatefulWidget {
  const ChangePasswordDialog({super.key});

  @override
  ConsumerState<ChangePasswordDialog> createState() =>
      _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<ChangePasswordDialog>
    with FormSending {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _nextFocus = FocusNode();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _nextFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(authRepositoryProvider);
    late String code;
    final done = await send(
      () async => code = await repo.changePassword(
          current: _current.text, next: _next.text),
      problem: _current.text.isEmpty
          ? 'Enter your current password.'
          : PasswordField.problem(_next.text),
    );
    if (!done || !mounted) return;
    TextInput.finishAutofillContext();
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Change password'),
        content: AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your other devices will be signed out, and you get a '
                  'new recovery code.'),
              const SizedBox(height: 16),
              PasswordField(
                controller: _current,
                label: 'Current password',
                next: _nextFocus,
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _next,
                label: 'New password',
                isNew: true,
                focusNode: _nextFocus,
                onDone: _save,
              ),
              FormError(error),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: busy ? null : _save,
            child: const Text('Save'),
          ),
        ],
      );
}
