import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_providers.dart';
import '../../features/journal/data/chat_providers.dart';
import '../../features/news/data/news_providers.dart';
import '../../features/notes/presentation/notes_screen.dart';
import '../../features/spiritual_life/data/spiritual_life_providers.dart';
import '../../features/today/data/today_providers.dart';
import '../../features/wallpapers/data/wallpaper_providers.dart';

/// Forgets everything loaded for a couple, so that the next person to use this
/// device, or the next couple of the same person, never sees it. The chat and
/// the notes look after themselves: see `chatSyncProvider`.
void clearCoupleData(WidgetRef ref) {
  for (final provider in <ProviderOrFamily>[
    calendarEventsProvider,
    dailyQuestionProvider,
    journalStreakProvider,
    latestNewsProvider,
    memoriesProvider,
    moodsProvider,
    newsProvider,
    openNoteProvider,
    prayerOccurrencesProvider,
    prayerPointsProvider,
    prayerSchedulesProvider,
    prayerStreakProvider,
    readingChaptersProvider,
    readingPlansProvider,
    readingStreakProvider,
    wallpapersProvider,
  ]) {
    ref.invalidate(provider);
  }
}
