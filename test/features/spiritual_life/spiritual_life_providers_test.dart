import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/spiritual_life/data/spiritual_life_providers.dart';
import 'package:ourhub/features/spiritual_life/data/spiritual_life_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'spiritual_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SpiritualServer server;
  late ProviderContainer container;

  Future<void> wait() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  /// Every state of [provider] from now on.
  Future<List<AsyncValue<Object?>>> states(
      ProviderListenable<AsyncValue<Object?>> provider) async {
    final seen = <AsyncValue<Object?>>[];
    container.listen(provider, (_, state) => seen.add(state));
    await wait();
    return seen..clear();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'user_id': 1});
    server = SpiritualServer();
    container = ProviderContainer(overrides: [
      apiClientProvider.overrideWithValue(server.dio),
      reminderServiceProvider
          .overrideWithValue(LocalReminderService(supported: false)),
    ]);
    addTearDown(container.dispose);
  });

  test('editing a prayer time asks for its days again, but keeps them shown',
      () async {
    server.addSchedule(1, 'Evening', [server.occurrence(0)]);
    final seen = await states(prayerOccurrencesProvider(1));
    server.requests.clear();
    await container
        .read(prayerSchedulesProvider.notifier)
        .save(1, title: 'Night', weekdays: [1], time: '22:00');
    await wait();
    expect(server.calls, contains('GET /prayer/schedules/1/occurrences'));
    expect(seen, isNotEmpty);
    expect(seen.every((state) => state.hasValue), isTrue);
  });

  test('editing a plan asks for its chapters again, but keeps them shown',
      () async {
    server.addPlan(1, 'John', days: [0, 1]);
    server.routes['PATCH /reading/plans/1'] =
        (_) => {...server.plans[1]!, 'today': const <Object>[], 'behind': 0};
    final seen = await states(readingChaptersProvider(1));
    server.requests.clear();
    await container.read(readingPlansProvider.notifier).save(
        1,
        ReadingPlanDraft(
            title: 'John',
            sourceType: 'bible',
            totalChapters: 2,
            startDate: today,
            endDate: today));
    await wait();
    expect(server.calls, contains('GET /reading/plans/1'));
    expect(seen, isNotEmpty);
    expect(seen.every((state) => state.hasValue), isTrue);
  });

  test("notes also reach today's chapters of the plan", () async {
    server.addPlan(1, 'John', days: [0, 1]);
    await states(readingPlansProvider);
    await states(readingChaptersProvider(1));
    final chapter = container.read(readingChaptersProvider(1)).value!.first;
    await container
        .read(readingChaptersProvider(1).notifier)
        .saveNotes(chapter, 'The Word');
    await wait();
    expect(container.read(readingPlansProvider).value!.single.today.single.notes,
        'The Word');
  });
}
