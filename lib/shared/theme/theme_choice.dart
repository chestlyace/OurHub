import 'package:flutter/widgets.dart' show Brightness;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ThemeChoice {
  dark('Dark'),
  light('Light'),
  device('Same as the device');

  const ThemeChoice(this.label);

  final String label;

  bool isLight(Brightness device) =>
      this == light ||
      this == ThemeChoice.device && device == Brightness.light;
}

/// Kept on this device only. `web/index.html` reads it too.
final themeChoiceProvider =
    StateNotifierProvider<ThemeChoiceNotifier, ThemeChoice>(
        (ref) => ThemeChoiceNotifier(ThemeChoice.dark));

class ThemeChoiceNotifier extends StateNotifier<ThemeChoice> {
  ThemeChoiceNotifier(super.state);

  static const _key = 'theme';

  /// Read before the first frame, so that the app doesn't change its colors.
  static Future<ThemeChoice> saved() async {
    final name = (await SharedPreferences.getInstance()).getString(_key);
    return ThemeChoice.values.asNameMap()[name] ?? ThemeChoice.dark;
  }

  Future<void> set(ThemeChoice choice) async {
    state = choice;
    await (await SharedPreferences.getInstance()).setString(_key, choice.name);
  }
}
