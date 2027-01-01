import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../journal/domain/moods.dart';
import '../../notes/presentation/note_format.dart' show pairProvider;
import '../data/today_providers.dart';

/// A month with the moods you both gave your messages, each in the color of
/// its person.
class MoodMonth extends ConsumerStatefulWidget {
  const MoodMonth({super.key});

  @override
  ConsumerState<MoodMonth> createState() => _MoodMonthState();
}

class _MoodMonthState extends ConsumerState<MoodMonth> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _move(int months) => setState(
      () => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) {
    final found =
        ref.watch(moodsProvider((year: _month.year, month: _month.month)));
    final shown = found.valueOrNull ?? const <DayMood>[];
    final isNow = _month.isAfter(DateTime.now()
        .subtract(const Duration(days: 32))) && _month.month == DateTime.now().month;
    return NeuCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              NeuButton(
                label: 'Previous month',
                onTap: () => _move(-1),
                child: const Icon(Icons.chevron_left,
                    color: NeuColors.onSurface),
              ),
              Expanded(
                child: Text(formatMonth(_month),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.headlineSm
                        .copyWith(color: NeuColors.onSurface)),
              ),
              NeuButton(
                label: 'Next month',
                onTap: isNow ? null : () => _move(1),
                child: Icon(Icons.chevron_right,
                    color: isNow
                        ? NeuColors.surfaceContainerHigh
                        : NeuColors.onSurface),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _grid(shown),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: Center(
              child: found.hasError && !found.isLoading
                  ? TextButton(
                      onPressed: () => ref.invalidate(moodsProvider),
                      child: const Text('Couldn’t load the moods. Try again'),
                    )
                  : _summary(shown, loading: found.isLoading),
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<DayMood> shown) {
    final first = weekOrder.indexOf(_month.weekday);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = (first + days + 6) ~/ 7;
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final weekday in weekOrder)
                Expanded(
                  child: Text(weekdayNames[weekday - 1][0],
                      textAlign: TextAlign.center,
                      style: AppTextStyles.labelCaps
                          .copyWith(color: NeuColors.onSurfaceVariant)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (var row = 0; row < rows; row++)
          Row(
            children: [
              for (var i = row * 7 - first + 1; i < row * 7 - first + 8; i++)
                Expanded(
                  child: i < 1 || i > days
                      ? const SizedBox(height: 48)
                      : _day(i, [
                          for (final mood in shown)
                            if (mood.day.day == i) mood
                        ]),
                ),
            ],
          ),
      ],
    );
  }

  Widget _day(int day, List<DayMood> found) {
    final pair = ref.watch(pairProvider);
    return Semantics(
      label: [
        '$day',
        for (final mood in found)
          '${pair.nameOf(mood.userId) ?? 'Partner'}: '
              '${moods[mood.mood]?.label ?? mood.mood}',
      ].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: 48,
        child: Column(
          children: [
            Text('$day',
                style: AppTextStyles.bodyMd.copyWith(
                    fontSize: 12,
                    color: found.isEmpty
                        ? NeuColors.onSurfaceVariant
                        : NeuColors.onSurface)),
            FittedBox(
              child: Row(
                children: [
                  for (final mood in found)
                    Icon(moods[mood.mood]?.icon ?? Icons.circle,
                        size: 18, color: pair.colorOf(mood.userId)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(List<DayMood> shown, {required bool loading}) {
    final pair = ref.watch(pairProvider);
    final counts = <int, Map<String, int>>{};
    for (final mood in shown) {
      final of = counts.putIfAbsent(mood.userId, () => {});
      of[mood.mood] = (of[mood.mood] ?? 0) + 1;
    }
    final text = [
      for (final MapEntry(key: id, value: of) in counts.entries)
        if (of.entries.reduce((a, b) => b.value > a.value ? b : a)
            case final most)
          '${pair.nameOf(id) ?? 'Partner'}: mostly '
              '${(moods[most.key]?.label ?? most.key).toLowerCase()}',
    ].join(' · ');
    return Text(
      loading && shown.isEmpty
          ? ''
          : text.isEmpty
              ? 'Add a mood to a message in the Journal to see it here.'
              : text,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
    );
  }
}
