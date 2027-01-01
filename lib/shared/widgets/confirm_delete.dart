import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Asks before deleting something. Returns whether the user agreed.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: NeuColors.surfaceContainerHigh,
      title: Text(title,
          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
      content: Text(
        message,
        style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel',
              style: TextStyle(color: NeuColors.onSurfaceVariant)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
