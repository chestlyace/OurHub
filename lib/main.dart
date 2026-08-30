import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/services/reminder_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final reminderService = LocalReminderService();
  await reminderService.init();

  runApp(ProviderScope(
    overrides: [
      reminderServiceProvider.overrideWithValue(reminderService),
    ],
    child: const App(),
  ));
}
