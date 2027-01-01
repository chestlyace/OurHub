import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/navigation.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/app_page.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_schedule.dart';
import 'prayer_tab.dart';
import 'reading_plan_card.dart';
import 'reading_tab.dart';
import 'small_parts.dart';

enum _Part { prayer, reading }

class SpiritualLifeScreen extends ConsumerStatefulWidget {
  const SpiritualLifeScreen({super.key});

  @override
  ConsumerState<SpiritualLifeScreen> createState() =>
      _SpiritualLifeScreenState();
}

class _SpiritualLifeScreenState extends ConsumerState<SpiritualLifeScreen> {
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  _Part _part = _Part.prayer;
  bool _wide = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(itemToOpenProvider, (_, item) => _openItem(item),
        fireImmediately: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyOf(String item) => _keys.putIfAbsent(item, GlobalKey.new);

  void _show(_Part part) {
    if (part == _part) return;
    if (!_wide && _scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _part = part);
  }

  /// Goes to what a notification was about, once it is there.
  Future<void> _openItem(String? item) async {
    if (item == null || tabOfItem(item) != HomeTab.spiritual) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final plan = idToOpen(item, 'reading');
    final schedule = idToOpen(item, 'prayer');
    _show(plan == null ? _Part.prayer : _Part.reading);

    bool isThere() => plan != null
        ? ref
                .read(readingPlansProvider)
                .valueOrNull
                ?.any((other) => other.id == plan) ??
            false
        : schedule == null ||
            (ref
                    .read(prayerSchedulesProvider)
                    .valueOrNull
                    ?.any((other) => other.id == schedule) ??
                false);
    // The copy on this device may be from before it was made.
    if (!isThere()) {
      await (plan != null
          ? ref.read(readingPlansProvider.notifier).load()
          : ref.read(prayerSchedulesProvider.notifier).load());
    }
    if (!mounted || ref.read(itemToOpenProvider) != item) return;
    ref.read(itemToOpenProvider.notifier).state = null;
    if (!isThere()) return;
    await WidgetsBinding.instance.endOfFrame;
    await _scrollTo(_keyOf(switch ((plan, schedule)) {
      (final id?, _) => 'reading-$id',
      (_, final id?) => 'prayer-$id',
      _ => 'points',
    }));
  }

  Future<void> _scrollTo(GlobalKey key) async {
    // Only what is near the screen is built.
    if (mounted && key.currentContext == null) _scroll.jumpTo(0);
    while (mounted &&
        key.currentContext == null &&
        _scroll.position.extentAfter > 0) {
      final position = _scroll.position;
      position.jumpTo(min(position.maxScrollExtent,
          position.pixels + position.viewportDimension));
      await WidgetsBinding.instance.endOfFrame;
    }
    final target = key.currentContext;
    if (target == null || !target.mounted) return;
    if (key.currentState case final ReadingPlanCardState plan) plan.open();
    await Scrollable.ensureVisible(
      target,
      duration: Motion.of(target, Motion.settle),
      curve: Motion.curve,
    );
  }

  Future<void> _refresh() => Future.wait([
        if (_wide || _part == _Part.prayer) ...[
          ref.read(prayerPointsProvider.notifier).refresh(),
          ref.read(prayerSchedulesProvider.notifier).refresh(),
          for (final schedule in ref.read(prayerSchedulesProvider).valueOrNull ??
              const <PrayerSchedule>[])
            ref.read(prayerOccurrencesProvider(schedule.id).notifier).refresh(),
          ref.refresh(prayerStreakProvider.future),
        ],
        if (_wide || _part == _Part.reading) ...[
          ref.read(readingPlansProvider.notifier).refresh(),
          ref.refresh(readingStreakProvider.future),
        ],
      ]);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          _wide = box.maxWidth >= sideBySide;
          return AppPage(
            title: 'OurSpiritual',
            controller: _scroll,
            onRefresh: _refresh,
            below: _wide
                ? null
                : Choice(
                    options: const {
                      _Part.prayer: 'Prayer',
                      _Part.reading: 'Reading',
                    },
                    value: _part,
                    onChanged: _show,
                  ),
            slivers: [
              if (_wide || _part == _Part.prayer) PrayerTab(keyOf: _keyOf),
              if (!_wide && _part == _Part.reading) ReadingTab(keyOf: _keyOf),
            ],
            right: _wide ? [ReadingTab(keyOf: _keyOf)] : null,
          );
        },
      );
}
