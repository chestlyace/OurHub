import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_message.dart';
import '../../../core/providers/couple_provider.dart';
import '../../auth/data/couple_repository.dart';
import '../../auth/presentation/widgets/fields.dart';

/// Lets the user choose a new PIN. Returns whether they did.
Future<bool> changePin(BuildContext context, WidgetRef ref,
    {bool forgotten = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final partner = ref.read(currentPartnerProvider)?.name;
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => ChangePinDialog(forgotten: forgotten),
  );
  if (changed != true) return false;
  messenger.showSnackBar(SnackBar(
      content: Text(partner == null
          ? 'PIN changed.'
          : 'PIN changed. Tell $partner the new one.')));
  return true;
}

/// Pops with true once the PIN has changed.
class ChangePinDialog extends ConsumerStatefulWidget {
  const ChangePinDialog({super.key, this.forgotten = false});

  /// Asks for the account's password instead of the current PIN.
  final bool forgotten;

  @override
  ConsumerState<ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends ConsumerState<ChangePinDialog>
    with FormSending {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  final _nextFocus = FocusNode();
  late bool _forgotten = widget.forgotten;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _next.dispose();
    _repeat.dispose();
    _nextFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(coupleRepositoryProvider);
    final done = await send(
      () => _forgotten
          ? repo.resetPin(password: _password.text, next: _next.text)
          : repo.changePin(current: _current.text, next: _next.text),
      problem: (_forgotten
              ? _password.text.isEmpty
                  ? 'Enter your password.'
                  : null
              : PinField.problem(_current.text)) ??
          PinField.problem(_next.text) ??
          (_next.text == _repeat.text ? null : "The new PINs don't match."),
      explain: _forgotten ? errorMessage : pinErrorMessage,
    );
    if (done && mounted) Navigator.of(context).pop(true);
  }

  void _forget() => setState(() {
        _forgotten = true;
        error = null;
      });

  @override
  Widget build(BuildContext context) {
    final partner = ref.watch(currentPartnerProvider)?.name;
    return AlertDialog(
      scrollable: true,
      title: Text(_forgotten ? 'Choose a new PIN' : 'Change PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('It changes for ${partner ?? 'your partner'} too.'),
          const SizedBox(height: 16),
          if (_forgotten)
            PasswordField(
              controller: _password,
              label: 'Your password',
              next: _nextFocus,
            )
          else ...[
            PinField(controller: _current, label: 'Current PIN'),
            TextButton(
              onPressed: busy ? null : _forget,
              child: const Text('Forgot the PIN?'),
            ),
          ],
          const SizedBox(height: 16),
          PinField(
              controller: _next, label: 'New PIN', focusNode: _nextFocus),
          const SizedBox(height: 16),
          PinField(
              controller: _repeat, label: 'Repeat new PIN', onDone: _save),
          FormError(error),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : _save,
          child: const Text('Save PIN'),
        ),
      ],
    );
  }
}
