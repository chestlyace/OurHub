import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../core/providers/live_changes.dart';
import '../../../core/providers/navigation.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/confirmation_row.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/try_save.dart';
import '../../calendar/data/calendar_providers.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../journal/domain/describe.dart';
import '../../news/data/news_providers.dart';
import '../../notes/data/notes_providers.dart';
import '../../notes/domain/note_page.dart';
import '../../notes/presentation/task_row.dart';
import '../../spiritual_life/data/spiritual_life_providers.dart';
import '../../spiritual_life/domain/bible.dart';
import '../../spiritual_life/domain/prayer_schedule.dart';
import '../data/today_providers.dart';
import 'memories_screen.dart' show yearsAgo;
import 'question_card.dart';

typedef TodaysPrayer = ({PrayerSchedule schedule, PrayerOccurrence occurrence});

/// The prayers of today, by time. Loading until every schedule is known.
final todaysPrayersProvider =
    Provider.autoDispose<AsyncValue<List<TodaysPrayer>>>((ref) {
      final today = ref.watch(todayProvider);
      final schedules = ref.watch(prayerSchedulesProvider);
      if (!schedules.hasValue) return schedules.whenData((_) => const []);
      // All at once, so that they load at the same time.
      final all = [
        for (final schedule in schedules.requireValue)
          (schedule, ref.watch(prayerOccurrencesProvider(schedule.id))),
      ];
      final found = <TodaysPrayer>[];
      for (final (schedule, occurrences) in all) {
        if (!occurrences.hasValue) return occurrences.whenData((_) => const []);
        for (final occurrence in occurrences.requireValue) {
          if (sameDay(occurrence.day, today)) {
            found.add((schedule: schedule, occurrence: occurrence));
          }
        }
      }
      return AsyncData(
        found..sort((a, b) => a.schedule.time.compareTo(b.schedule.time)),
      );
    });

typedef OpenTask = ({NotePage page, NoteTask task});

/// Your open tasks and those for both: what is due first, then to-do lists.
final openTasksProvider = Provider<List<OpenTask>>((ref) {
  final me = ref.watch(currentUserProvider)?.id;
  final pages = ref.watch(allNotesProvider).valueOrNull ?? const <NotePage>[];
  final tasks = [
    for (final page in pages)
      if (!page.props.deleted && !page.props.isTemplate)
        for (final task in page.tasks)
          if (!task.done &&
              task.text.trim().isNotEmpty &&
              (task.personId == null || task.personId == me) &&
              (task.due != null || page.props.kind == 'todo'))
            (page: page, task: task),
  ];
  final later = DateTime(9999);
  return tasks
    ..sort((a, b) => (a.task.due ?? later).compareTo(b.task.due ?? later));
});

/// The first screen: what today holds for you both.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  static const _tasksShown = 5;
  static const _newsShown = 3;

  final _scroll = ScrollController();
  late Timer _midnight;
  late final AppLifecycleListener _lifecycle;
  bool _allNews = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _waitForMidnight();
    // A sleeping phone stops timers.
    _lifecycle = AppLifecycleListener(onShow: _checkDay);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show(ref.read(itemToOpenProvider));
    });
  }

  void _waitForMidnight() {
    final now = DateTime.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        _checkDay();
        _waitForMidnight();
      },
    );
  }

  /// Everything that is ticked day by day begins anew.
  void _checkDay() {
    if (sameDay(ref.read(todayProvider), DateTime.now())) return;
    ref.invalidate(todayProvider);
    ref.read(liveChangesProvider).add(LiveArea.everything);
  }

  @override
  void dispose() {
    _midnight.cancel();
    _lifecycle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The question and the news are at the top.
  void _show(String? item) {
    if (tabOfItem(item) != HomeTab.today) return;
    ref.read(itemToOpenProvider.notifier).state = null;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _refresh() => Future.wait([
    ref.read(dailyQuestionProvider.notifier).refresh(),
    ref.read(calendarEventsProvider.notifier).refresh(),
    ref.read(prayerSchedulesProvider.notifier).refresh(),
    ref.read(readingPlansProvider.notifier).refresh(),
    ref.read(newsProvider.notifier).refresh(),
    ref.refresh(memoriesProvider.future),
    for (final schedule
        in ref.read(prayerSchedulesProvider).valueOrNull ??
            const <PrayerSchedule>[])
      ref.read(prayerOccurrencesProvider(schedule.id).notifier).refresh(),
  ]);

  Future<void> _thinkOfThem(String partner) async {
    if (_sending) return;
    setState(() => _sending = true);
    lightTap();
    final sent = await trySave(
      context,
      ref.read(newsProvider.notifier).thinkOfYou,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (sent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$partner knows you’re thinking of them.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    ref.listen(itemToOpenProvider, (_, item) => _show(item));
    final partner = ref.watch(currentPartnerProvider);
    return AppPage(
      title: 'Today',
      controller: _scroll,
      onRefresh: _refresh,
      below: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              formatShortDate(today),
              style: AppTextStyles.bodyLg.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
            ),
            if (partner != null)
              NeuPillButton(
                onTap: _sending ? null : () => _thinkOfThem(partner.name),
                label: 'Tell ${partner.name} you’re thinking of them',
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.favorite,
                      size: 16,
                      color: NeuColors.tertiary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Thinking of you',
                        style: AppTextStyles.bodyMd.copyWith(
                          color: NeuColors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      slivers: [
        if (partner == null && ref.watch(coupleWithUserProvider).hasValue)
          ..._section(
            'Just you so far',
            SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.favorite_border,
                text: 'Send your partner the invite code to share this space.',
                action: 'Show the invite code',
                onAction: () => context.push('/settings'),
              ),
            ),
          ),
        ..._question(),
        ..._prayers(),
        ..._reading(),
      ],
      right: [..._events(today), ..._tasks(), ..._news(), ..._memories()],
    );
  }

  List<Widget> _section(
    String title,
    Widget content, {
    List<Widget> trailing = const [],
  }) => [
    SliverToBoxAdapter(child: SectionTitle(title, trailing: trailing)),
    content,
    const SliverToBoxAdapter(child: SizedBox(height: 20)),
  ];

  Widget _quiet(String label, VoidCallback onTap) =>
      TextButton(onPressed: onTap, child: Text(label));

  List<Widget> _question() => _section(
    'Question of the day',
    SliverLoaded(
      value: ref.watch(dailyQuestionProvider),
      failed: 'Couldn’t load today’s question',
      onRetry: ref.read(dailyQuestionProvider.notifier).load,
      skeletons: const [SkeletonCard(height: 168)],
      builder: (context, question) =>
          SliverToBoxAdapter(child: QuestionCard(question: question)),
    ),
    trailing: [_quiet('Earlier', () => context.push('/questions'))],
  );

  List<Widget> _prayers() {
    final prayers = ref.watch(todaysPrayersProvider);
    if (prayers.valueOrNull?.isEmpty ?? false) return const [];
    return _section(
      'Prayer',
      SliverLoaded(
        value: prayers,
        failed: 'Couldn’t load today’s prayer',
        onRetry: () {
          ref.invalidate(prayerSchedulesProvider);
          ref.invalidate(prayerOccurrencesProvider);
        },
        skeletons: const [SkeletonCard()],
        builder: (context, prayers) => SliverList.separated(
          itemCount: prayers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final (:schedule, :occurrence) = prayers[i];
            return _Card(
              key: ValueKey((schedule.id, occurrence.occurrenceDate)),
              title: schedule.title,
              detail: formatClock(schedule.time),
              onTap: () => openItem(ref, 'prayer-${schedule.id}'),
              child: ConfirmationRow(
                mineDone: occurrence.mineDone,
                partnerDone: occurrence.partnerDone,
                about: schedule.title,
                onToggle: () => trySave(
                  context,
                  () => ref
                      .read(prayerOccurrencesProvider(schedule.id).notifier)
                      .toggle(occurrence),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _reading() {
    final plans = ref
        .watch(readingPlansProvider)
        .whenData(
          (plans) => [
            for (final plan in plans)
              for (final chapter in plan.today) (plan: plan, chapter: chapter),
          ],
        );
    if (plans.valueOrNull?.isEmpty ?? false) return const [];
    return _section(
      'Reading',
      SliverLoaded(
        value: plans,
        failed: 'Couldn’t load today’s reading',
        onRetry: ref.read(readingPlansProvider.notifier).load,
        skeletons: const [SkeletonCard()],
        builder: (context, readings) => SliverList.separated(
          itemCount: readings.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final (:plan, :chapter) = readings[i];
            final name = chapterName(plan, chapter.chapterNumber);
            return _Card(
              key: ValueKey((plan.id, chapter.chapterNumber)),
              title: name,
              detail: plan.title,
              onTap: () => openItem(ref, 'reading-${plan.id}'),
              child: ConfirmationRow(
                mineDone: chapter.mineDone,
                partnerDone: chapter.partnerDone,
                about: name,
                onToggle: () => trySave(
                  context,
                  () => ref
                      .read(readingPlansProvider.notifier)
                      .toggleChapter(plan.id, chapter),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _events(DateTime today) {
    final events = ref
        .watch(calendarEventsProvider)
        .whenData((events) => upcomingEvents(events, today, 3));
    return _section(
      'Coming up',
      SliverLoaded(
        value: events,
        failed: 'Couldn’t load your events',
        onRetry: ref.read(calendarEventsProvider.notifier).load,
        skeletons: const [SkeletonCard()],
        builder: (context, events) => events.isEmpty
            ? SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.event_outlined,
                  text: 'Nothing planned yet.',
                  action: 'Open the calendar',
                  onAction: () => ref.read(homeTabProvider.notifier).state =
                      HomeTab.calendar,
                ),
              )
            : SliverList.separated(
                itemCount: events.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) => _event(events[i], today),
              ),
      ),
    );
  }

  Widget _event(EventOccurrence occurrence, DateTime today) {
    final EventOccurrence(:event, :start) = occurrence;
    final day = formatComingDay(start, now: today);
    final days = daysUntil(start, now: today);
    return _Card(
      title: event.title,
      detail: [
        event.allDay ? day : '$day · ${formatTime(start)}',
        if (days > 1) countdown(start, now: today),
      ].join(' · '),
      icon: event.isMajor ? Icons.star_rounded : null,
      onTap: () => openItem(ref, 'event-${event.id}'),
    );
  }

  List<Widget> _tasks() {
    final tasks = ref.watch(openTasksProvider);
    if (tasks.isEmpty) return const [];
    return _section(
      'To do',
      SliverItems<OpenTask>(
        items: tasks.take(_tasksShown).toList(),
        idOf: (item) => '${item.page.id} ${item.task.offset}',
        itemBuilder: (context, item) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: NeuCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: TaskRow(
              page: item.page,
              task: item.task,
              onOpen: () => context.push('/notes/page?id=${item.page.id}'),
            ),
          ),
        ),
      ),
      trailing: [
        _quiet(
          tasks.length > _tasksShown ? 'All ${tasks.length}' : 'Notes',
          () => ref.read(homeTabProvider.notifier).state = HomeTab.notes,
        ),
      ],
    );
  }

  List<Widget> _news() {
    final news = ref.watch(newsProvider).valueOrNull ?? const [];
    final partner = ref.watch(currentPartnerProvider);
    if (news.isEmpty || partner == null) return const [];
    return _section(
      'From ${partner.name}',
      SliverToBoxAdapter(
        child: NeuCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final item in _allNews ? news : news.take(_newsShown))
                Pressable(
                  onTap: item.kind == 'thinking'
                      ? null
                      : () => openItem(ref, item.tag),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.text,
                            style: AppTextStyles.bodyMd.copyWith(
                              color: NeuColors.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          sameDay(item.createdAt.toLocal(), DateTime.now())
                              ? formatTime(item.createdAt)
                              : formatDay(item.createdAt),
                          style: AppTextStyles.bodyMd.copyWith(
                            fontSize: 12,
                            color: NeuColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (news.length > _newsShown)
                _quiet(
                  _allNews ? 'Show less' : 'Show all of this week',
                  () => setState(() => _allNews = !_allNews),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _memories() {
    final memory = ref.watch(memoriesProvider).valueOrNull?.firstOrNull;
    return _section(
      'Memories',
      SliverToBoxAdapter(
        child: _Card(
          title: memory == null
              ? 'Your moods and memories'
              : 'On this day, ${yearsAgo(memory.createdAt)}',
          detail: memory == null
              ? 'This day in earlier years, and how you both felt'
              : describe(memory),
          icon: Icons.auto_stories_outlined,
          onTap: () => context.push('/memories'),
        ),
      ),
    );
  }
}

/// A title and a line about it, which open where it belongs, and what can be
/// done here.
class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.title,
    required this.detail,
    required this.onTap,
    this.icon,
    this.child,
  });

  final String title;
  final String detail;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: NeuColors.tertiary),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.headlineSm.copyWith(
                  color: NeuColors.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.chevron_right, color: NeuColors.onSurfaceVariant),
      ],
    );
    const padding = EdgeInsets.symmetric(horizontal: 20, vertical: 16);
    if (child == null) {
      return NeuCard(onTap: onTap, padding: padding, child: heading);
    }
    return NeuCard(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(onTap: onTap, child: heading),
          const SizedBox(height: 8),
          child!,
        ],
      ),
    );
  }
}
