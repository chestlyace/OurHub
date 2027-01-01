import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_providers.dart';
import '../../features/goals/data/goals_providers.dart';
import '../../features/journal/data/chat_providers.dart';
import '../../features/spiritual_life/data/spiritual_life_providers.dart';

/// Forgets everything loaded for a couple, so that the next person to use this
/// device, or the next couple of the same person, never sees it. The chat looks
/// after itself: see `chatSyncProvider`.
void clearCoupleData(WidgetRef ref) {
  for (final provider in <ProviderOrFamily>[
    calendarEventsProvider,
    goalsProvider,
    goalDetailProvider,
    journalStreakProvider,
    prayerPointsProvider,
    prayerSchedulesProvider,
    prayerStreakProvider,
    readingPlansProvider,
    readingStreakProvider,
  ]) {
    ref.invalidate(provider);
  }
}
