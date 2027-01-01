import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// For the button in a dialog that can't be undone.
final dangerousStyle = FilledButton.styleFrom(
  backgroundColor: NeuColors.errorContainer,
  foregroundColor: NeuColors.onErrorContainer,
);

/// Whether the user agrees.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  bool dangerous = false,
}) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: dangerous ? dangerousStyle : null,
          onPressed: () {
            if (dangerous) warningTap();
            Navigator.pop(context, true);
          },
          child: Text(action),
        ),
      ],
    ),
  );
  return agreed ?? false;
}

/// Asks before deleting something. Returns whether the user agreed.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) =>
    confirm(context,
        title: title, text: message, action: 'Delete', dangerous: true);
