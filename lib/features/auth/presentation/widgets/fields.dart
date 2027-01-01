import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/error_message.dart';
import '../../../../shared/theme/app_theme.dart';

/// Sends a form, and says in [FormError] what went wrong.
mixin FormSending<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  bool busy = false;
  String? error;

  /// Whether [work] was done. [problem] is something that the user has to fill
  /// in first.
  Future<bool> send(
    Future<void> Function() work, {
    String? problem,
    String Function(Object error) explain = errorMessage,
  }) async {
    if (busy) return false;
    setState(() => error = problem);
    if (problem != null) return false;
    setState(() => busy = true);
    try {
      await work();
      return true;
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

/// Keeps its room while there is nothing wrong, so that nothing jumps.
class FormError extends StatelessWidget {
  const FormError(this.error, {super.key, this.centered = false});

  final String? error;
  final bool centered;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Semantics(
          liveRegion: true,
          child: Text(
            error ?? '',
            textAlign: centered ? TextAlign.center : null,
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error),
          ),
        ),
      );
}

const _noBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
  borderSide: BorderSide.none,
);

InputDecoration fieldDecoration(String label, {String? help, Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: NeuColors.onSurfaceVariant),
      helperText: help,
      helperMaxLines: 3,
      helperStyle:
          AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
      filled: true,
      fillColor: NeuColors.surfaceContainer,
      border: _noBorder,
      focusedBorder: _noBorder.copyWith(
          borderSide: const BorderSide(color: NeuColors.primary, width: 2)),
      counterText: '',
      suffixIcon: suffix,
    );

class EmailField extends StatelessWidget {
  const EmailField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        decoration: fieldDecoration('Email'),
      );
}

/// What is wrong with a typed email address, if anything.
String? emailProblem(String email) =>
    email.contains('@') ? null : 'Enter your email address.';

class NameField extends StatelessWidget {
  const NameField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.givenName],
        decoration: fieldDecoration('Your name'),
      );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.isNew = false,
    this.focusNode,
    this.next,
    this.onDone,
  });

  final TextEditingController controller;
  final String label;

  /// Chosen here, rather than known already.
  final bool isNew;

  /// The field after this one. Without it, [onDone] sends the form.
  final FocusNode? next;
  final VoidCallback? onDone;
  final FocusNode? focusNode;

  static String? problem(String password) => password.length < 8
      ? 'A password needs at least 8 characters.'
      : null;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      obscureText: !_shown,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      textInputAction:
          widget.next == null ? TextInputAction.done : TextInputAction.next,
      autofillHints: [
        widget.isNew ? AutofillHints.newPassword : AutofillHints.password
      ],
      // Otherwise "next" goes to the button in this field.
      onEditingComplete: widget.next?.requestFocus,
      onSubmitted: (_) => widget.onDone?.call(),
      decoration: fieldDecoration(
        widget.label,
        help: widget.isNew ? 'At least 8 characters' : null,
        suffix: IconButton(
          tooltip: _shown ? 'Hide password' : 'Show password',
          icon: Icon(_shown
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined),
          onPressed: () => setState(() => _shown = !_shown),
        ),
      ),
    );
  }
}

/// Four digits. They are only hidden where somebody has them already.
class PinField extends StatelessWidget {
  const PinField({
    super.key,
    required this.controller,
    required this.label,
    this.help,
    this.hidden = true,
    this.focusNode,
    this.onDone,
  });

  final TextEditingController controller;
  final String label;
  final String? help;
  final bool hidden;
  final FocusNode? focusNode;

  /// Sends the form from the last field.
  final VoidCallback? onDone;

  static String? problem(String pin) =>
      pin.length == 4 ? null : 'A PIN has 4 digits.';

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: hidden,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.number,
        textInputAction:
            onDone == null ? TextInputAction.next : TextInputAction.done,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 4,
        onSubmitted: onDone == null ? null : (_) => onDone!(),
        decoration: fieldDecoration(label, help: help),
      );
}
