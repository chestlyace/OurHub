import 'package:flutter/material.dart';

import '../../core/network/error_message.dart';

/// Runs [save] and tells the user when it fails. Returns whether it worked.
Future<bool> trySave(BuildContext context, Future<void> Function() save) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await save();
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    return false;
  }
}
