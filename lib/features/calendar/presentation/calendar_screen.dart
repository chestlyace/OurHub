import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/navigation.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/reveal.dart';
import '../data/calendar_providers.dart';
import '../domain/calendar_event.dart';
import 'choice_pills.dart';
import 'day_pages.dart';
import 'event_card.dart';
import 'event_form_sheet.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  static const _upcomingShown = 10;

  CalendarView _view = CalendarView.month;
  late int _page = _view.pageOf(DateTime.now());
  DateTime? _selected;

  bool get _showsToday => _page == _view.pageOf(DateTime.now());

  /// The day in front of the user, such as for a new event.
  DateTime get _day =>
      _selected ??
      (_showsToday ? dayOf(DateTime.now()) : _view.firstDay(_page));

  void _goTo(int page) => setState(() {
        _page = max(0, page);
        _selected = null;
      });

  void _changeView(CalendarView view) => setState(() {
        _page = view.pageOf(_day);
        _view = view;
      });

  void _tapDay(DateTime day) => setState(() =>
      _selected = _selected != null && sameDay(day, _selected!) ? null : day);

  Future<void> _openForm([CalendarEvent? event]) =>
      EventFormSheet.show(context, initial: event, anchorDay: _day);

  CalendarEvent? _eventWith(int id) => ref
      .read(calendarEventsProvider)
      .valueOrNull
      ?.where((event) => event.id == id)
      .firstOrNull;

  /// Opens the event of a notification that was tapped.
  Future<void> _openItem() async {
    int? wanted() => idToOpen(ref.read(itemToOpenProvider), 'event');
    final id = wanted();
    if (id == null) return;
    // It may have just been added or changed, so the list here may be old.
    final loading = ref.read(calendarEventsProvider.notifier).load();
    await (_eventWith(id) == null
        ? loading
        : loading.timeout(const Duration(seconds: 2), onTimeout: () {}));
    // While the PIN or another screen is on top, it waits.
    if (!mounted || wanted() != id || !ModalRoute.of(context)!.isCurrent) {
      return;
    }
    ref.read(itemToOpenProvider.notifier).state = null;
    final event = _eventWith(id);
    if (event == null) return;
    final today = dayOf(DateTime.now());
    final next = upcomingEvents([event], today, 1).firstOrNull ??
        event.occurrences(event.startAt.toLocal(), today).lastOrNull;
    setState(() {
      _selected = dayOf(next?.start ?? event.startAt.toLocal());
      _page = max(0, _view.pageOf(_selected!));
    });
    await _openForm(event);
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(calendarEventsProvider);
    final item = ref.watch(itemToOpenProvider);
    if (idToOpen(item, 'event') != null &&
        (ModalRoute.isCurrentOf(context) ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openItem();
      });
    }
    final notifier = ref.read(calendarEventsProvider.notifier);
    return AppPage(
      title: 'OurCalendar',
      onRefresh: notifier.refresh,
      button: FloatingAdd(label: 'New event', onTap: _openForm),
      slivers: [
        SliverToBoxAdapter(child: _controls()),
        SliverToBoxAdapter(child: _days(events.valueOrNull ?? const [])),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
      right: [
        SliverLoaded(
          value: events,
          failed: "Couldn't load your events",
          onRetry: notifier.load,
          builder: (_, events) => _list(events),
        ),
      ],
    );
  }

  Widget _controls() {
    final unit = _view.label.toLowerCase();
    Widget arrow(IconData icon, String label, int step) => NeuButton(
          label: label,
          onTap: () => _goTo(_page + step),
          child: Icon(icon, color: NeuColors.onSurface),
        );
    return Column(
      children: [
        Row(
          children: [
            arrow(Icons.chevron_left, 'Previous $unit', -1),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _view.title(_page),
                    maxLines: 1,
                    style: AppTextStyles.headlineMd
                        .copyWith(color: NeuColors.onSurface),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            arrow(Icons.chevron_right, 'Next $unit', 1),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              ChoicePills(
                options: {
                  for (final view in CalendarView.values) view: view.label
                },
                selected: _view,
                onChanged: _changeView,
              ),
              if (!_showsToday)
                TextButton(
                  onPressed: () => _goTo(_view.pageOf(DateTime.now())),
                  child: const Text('Today'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _days(List<CalendarEvent> events) => NeuCard(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
        // The days keep their size, so their numbers can't grow without end.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Column(
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    for (final weekday in weekOrder)
                      Expanded(
                        child: Text(
                          weekdayNames[weekday - 1].substring(0, 3),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: AppTextStyles.labelCaps
                              .copyWith(color: NeuColors.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: Motion.of(context, Motion.open),
                curve: Motion.curve,
                height: _view.rows(_page) * dayHeight,
                child: DayPages(
                  key: ValueKey(_view),
                  view: _view,
                  page: _page,
                  onPage: _goTo,
                  events: events,
                  selected: _selected,
                  onTap: _tapDay,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _list(List<CalendarEvent> events) {
    final now = DateTime.now();
    final selected = _selected;
    final major = selected != null
        ? null
        : upcomingEvents([
            for (final event in events)
              if (event.isMajor) event
          ], now, 1)
            .where((next) => !next.start
                .isAfter(DateTime(now.year + 1, now.month, now.day, 23, 59)))
            .firstOrNull;
    final shown = selected != null
        ? eventsOnDay(events, selected)
        : upcomingEvents([
            for (final event in events)
              if (event.id != major?.event.id) event
          ], now, _upcomingShown);

    return SliverMainAxisGroup(
      slivers: [
        if (major != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: ComingUpCard(major, onTap: () => _openForm(major.event)),
            ),
          ),
        if (shown.isNotEmpty || major == null)
          SliverToBoxAdapter(
            child: SectionTitle(
                selected == null ? 'Upcoming' : formatFullDay(selected)),
          ),
        SliverItems(
          // Another day is another list, which has nothing to open or close.
          key: ValueKey(selected),
          items: shown,
          idOf: (occurrence) => '${occurrence.event.id} ${occurrence.start}',
          itemBuilder: (_, occurrence) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: EventCard(
              occurrence,
              showDate: selected == null,
              onTap: () => _openForm(occurrence.event),
            ),
          ),
        ),
        if (shown.isEmpty && major == null)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.event_outlined,
              text: selected == null
                  ? 'Nothing planned yet.'
                  : 'Nothing planned for this day.',
              action: 'Add an event',
              onAction: _openForm,
            ),
          ),
      ],
    );
  }
}
