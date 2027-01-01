import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The main screens, in the order of the tabs.
enum HomeTab { today, journal, notes, calendar, spiritual }

final homeTabProvider = StateProvider<HomeTab>((ref) => HomeTab.today);

/// The name of something a screen still has to open, such as `event-5`, after
/// a notification was tapped. The screen that it belongs to clears it.
final itemToOpenProvider = StateProvider<String?>((ref) => null);

/// The number in [itemToOpenProvider]'s name when it begins with [kind].
int? idToOpen(String? item, String kind) {
  final match = RegExp('^$kind-(\\d+)').firstMatch(item ?? '');
  return match == null ? null : int.parse(match.group(1)!);
}

/// Where a tapped notification leads, apart from messages and notes.
HomeTab? tabOfItem(String? item) => switch (item?.split('-').first) {
      'event' => HomeTab.calendar,
      'prayer' || 'points' || 'reading' => HomeTab.spiritual,
      'question' || 'thinking' => HomeTab.today,
      _ => null,
    };

/// Shows what [item] names on the screen that it belongs to.
void openItem(WidgetRef ref, String item) {
  final tab = tabOfItem(item);
  if (tab == null) return;
  ref.read(homeTabProvider.notifier).state = tab;
  ref.read(itemToOpenProvider.notifier).state = item;
}
