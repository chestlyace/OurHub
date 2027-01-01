import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_card.dart';
import '../data/today_providers.dart';
import '../domain/daily_question.dart';
import 'question_card.dart';

/// The questions of earlier days, with what you both answered.
class QuestionsScreen extends ConsumerStatefulWidget {
  const QuestionsScreen({super.key});

  @override
  ConsumerState<QuestionsScreen> createState() => _QuestionsScreenState();
}

class _QuestionsScreenState extends ConsumerState<QuestionsScreen> {
  AsyncValue<List<DailyQuestion>> _questions = const AsyncLoading();
  bool _hasMore = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await AsyncValue.guard(_refresh);
    if (mounted && loaded.hasError) {
      setState(() =>
          _questions = AsyncError(loaded.error!, loaded.stackTrace!));
    }
  }

  Future<void> _refresh() async {
    final page = await loadQuestions(ref);
    if (!mounted) return;
    setState(() {
      _questions = AsyncData(page.questions);
      _hasMore = page.hasMore;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    final shown = _questions.requireValue;
    final page = await AsyncValue.guard(
        () => loadQuestions(ref, before: shown.last.day));
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      if (page case AsyncData(:final value)
          when identical(shown, _questions.valueOrNull)) {
        _questions = AsyncData([...shown, ...value.questions]);
        _hasMore = value.hasMore;
      }
    });
    if (page.hasError) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t load more questions.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Earlier questions',
      isTab: false,
      onRefresh: _refresh,
      slivers: [
        SliverLoaded(
          value: _questions,
          failed: 'Couldn’t load the questions',
          onRetry: () {
            setState(() => _questions = const AsyncLoading());
            _load();
          },
          builder: (context, questions) => questions.isEmpty
              ? const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.question_answer_outlined,
                    text: 'The questions you have answered come here.',
                  ),
                )
              : SliverList.separated(
                  itemCount: questions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, i) => _Earlier(questions[i]),
                ),
        ),
        if (_hasMore)
          SliverToBoxAdapter(
            child: TextButton(
              onPressed: _loadingMore ? null : _loadMore,
              child: Text(_loadingMore ? 'Loading' : 'Show more'),
            ),
          ),
      ],
    );
  }
}

class _Earlier extends StatelessWidget {
  const _Earlier(this.question);

  final DailyQuestion question;

  @override
  Widget build(BuildContext context) => NeuCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(formatDay(question.day),
                style: AppTextStyles.bodyMd
                    .copyWith(color: NeuColors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(question.question,
                style: AppTextStyles.headlineSm
                    .copyWith(color: NeuColors.onSurface)),
            const SizedBox(height: 16),
            Answers(question: question),
          ],
        ),
      );
}
