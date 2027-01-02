import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/services/reminder_service.dart';
import 'shared/theme/theme_choice.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final reminderService = LocalReminderService();
  await reminderService.init();

  final theme = await ThemeChoiceNotifier.saved();

  runApp(ProviderScope(
    overrides: [
      reminderServiceProvider.overrideWithValue(reminderService),
      themeChoiceProvider.overrideWith((ref) => ThemeChoiceNotifier(theme)),
    ],
    child: const App(),
  ));
}
