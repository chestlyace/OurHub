import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_providers.dart';
import '../../features/goals/data/goals_providers.dart';
import '../../features/journal/data/journal_providers.dart';
import '../../features/journal/data/journal_realtime_service.dart';
import '../../features/spiritual_life/data/spiritual_life_providers.dart';

/// Forgets everything loaded for a couple, so that the next person to use this
/// device, or the next couple of the same person, never sees it.
void clearCoupleData(WidgetRef ref) {
  for (final provider in <ProviderOrFamily>[
    calendarEventsProvider,
    goalsProvider,
    goalDetailProvider,
    journalFilterProvider,
    journalFeedProvider,
    journalStreakProvider,
    journalRealtimeProvider,
    prayerPointsProvider,
    prayerSchedulesProvider,
    prayerStreakProvider,
    readingPlansProvider,
    readingStreakProvider,
  ]) {
    ref.invalidate(provider);
  }
}
