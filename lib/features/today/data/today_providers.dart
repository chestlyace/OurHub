import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/providers/live_changes.dart';
import '../../../core/providers/live_notifier.dart';
import '../../../core/services/reminder_service.dart';
import '../../../shared/dates.dart';
import '../../journal/data/chat_background.dart' show promptsKey;
import '../../journal/domain/chat_message.dart';
import '../domain/daily_question.dart';

/// The Today screen renews it at midnight.
final todayProvider = Provider<DateTime>((ref) => dayOf(DateTime.now()));

final dailyQuestionProvider =
    StateNotifierProvider<DailyQuestionNotifier, AsyncValue<DailyQuestion>>(
        DailyQuestionNotifier.new);

class DailyQuestionNotifier extends LiveNotifier<DailyQuestion> {
  DailyQuestionNotifier(super.ref)
      : super(path: '/questions/today', area: LiveArea.question);

  @override
  DailyQuestion parse(Json json) => DailyQuestion.fromJson(json);

  @override
  void onConfirmed(DailyQuestion value) => unawaited(syncReminder());

  /// Also after the user turned it on or off.
  Future<void> syncReminder() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    await ref.read(reminderServiceProvider).syncQuestion(
          wanted: prefs.getBool(promptsKey) ?? true,
          answered: state.valueOrNull?.myAnswer != null,
        );
  }

  Future<void> answer(DailyQuestion question, String text) async {
    try {
      await change<DailyQuestion>(
        send: () async {
          final response = await ref.read(apiClientProvider).put(
              '/questions/today',
              data: {'text': text, 'day': isoDay(question.day)});
          return DailyQuestion.fromJson(Json.from(response.data as Map));
        },
        then: (_, saved) => saved,
      );
    } catch (_) {
      // There may be a new question by now.
      if (mounted) unawaited(load());
      rethrow;
    }
  }
}

typedef QuestionPage = ({List<DailyQuestion> questions, bool hasMore});

/// Earlier questions, those before [before] or the newest.
Future<QuestionPage> loadQuestions(WidgetRef ref, {DateTime? before}) async {
  final response = await ref.read(apiClientProvider).get('/questions',
      queryParameters: {if (before != null) 'before': isoDay(before)});
  final json = Json.from(response.data as Map);
  return (
    questions: [
      for (final question in json['questions'] as List)
        DailyQuestion.fromJson(question as Json)
    ],
    hasMore: json['has_more'] as bool,
  );
}

/// What you two wrote on this day in earlier years.
final memoriesProvider = FutureProvider<List<ChatMessage>>((ref) async {
  ref.reloadOn(LiveArea.everything);
  final response = await ref.watch(apiClientProvider).get('/journal/memories');
  return [
    for (final entry in (response.data as Map)['entries'] as List)
      ChatMessage.fromJson(entry as Json)
  ];
});

typedef DayMood = ({DateTime day, int userId, String mood});

/// The moods of a month, from the messages that have one.
final moodsProvider = FutureProvider.autoDispose
    .family<List<DayMood>, ({int year, int month})>((ref, month) async {
  final response = await ref.watch(apiClientProvider).get('/journal/moods',
      queryParameters: {'year': month.year, 'month': month.month});
  return [
    for (final mood in (response.data as Map)['moods'] as List)
      (
        day: DateTime.parse(mood['day'] as String),
        userId: mood['user_id'] as int,
        mood: mood['mood'] as String,
      )
  ];
});
