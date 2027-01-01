import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/confirmation_row.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/try_save.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_point.dart';
import 'add_prayer_point_sheet.dart';
import 'row_window.dart';
import 'sheets.dart';
import 'small_parts.dart';

String? _prayedOn(PrayerPoint point) => switch (point.daysPrayed) {
      0 => null,
      1 => 'Prayed on 1 day',
      final days => 'Prayed on $days days',
    };

Future<void> _delete(
    BuildContext context, WidgetRef ref, PrayerPoint point) async {
  final confirmed = await confirmDelete(
    context,
    title: 'Delete prayer point?',
    message: '“${point.title}” goes for both of you.',
  );
  if (!confirmed || !context.mounted) return;
  await trySave(
      context, () => ref.read(prayerPointsProvider.notifier).remove(point.id));
}

final _quiet =
    AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant);

/// Something you both pray for, with today's ticks.
class PrayerPointCard extends ConsumerWidget {
  const PrayerPointCard({super.key, required this.point});
  final PrayerPoint point;

  Future<void> _answered(BuildContext context, WidgetRef ref) async {
    // By the time it is saved, this card is gone.
    final messenger = ScaffoldMessenger.of(context);
    doubleTap();
    final saved = await trySave(context,
        () => ref.read(prayerPointsProvider.notifier).setAnswered(point, true));
    if (!saved) return;
    messenger.showSnackBar(SnackBar(
      content: Text('“${point.title}” is answered. '
          'It is now with your answered prayers.'),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final note = point.note ?? '';
    final prayedOn = _prayedOn(point);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    point.title,
                    style: AppTextStyles.headlineSm
                        .copyWith(color: NeuColors.onSurface),
                  ),
                ),
                ItemMenuButton(
                  name: point.title,
                  onEdit: () =>
                      showSheet(context, AddPrayerPointSheet(initial: point)),
                  onDelete: () => _delete(context, ref, point),
                ),
              ],
            ),
            if (note.isNotEmpty) Text(note, style: _quiet),
            if (point.authorName case final author?)
              Text('Added by $author', style: _quiet),
            ConfirmationRow(
              mineDone: point.mineDone,
              partnerDone: point.partnerDone,
              about: '${point.title}, today',
              onToggle: () => trySave(context,
                  () => ref.read(prayerPointsProvider.notifier).toggle(point)),
            ),
            Row(
              children: [
                Expanded(child: Text(prayedOn ?? '', style: _quiet)),
                QuietButton(
                  'Answered',
                  label: 'Mark ${point.title} as answered',
                  icon: Icons.check,
                  onTap: () => _answered(context, ref),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The prayers that were answered, behind a line that counts them.
class AnsweredPrayers extends ConsumerStatefulWidget {
  const AnsweredPrayers({super.key, required this.points});

  /// The latest first.
  final List<PrayerPoint> points;

  @override
  ConsumerState<AnsweredPrayers> createState() => _AnsweredPrayersState();
}

class _AnsweredPrayersState extends ConsumerState<AnsweredPrayers> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final count = points.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MoreButton(
          count == 1 ? '1 answered prayer' : '$count answered prayers',
          open: _open,
          onTap: () => setState(() => _open = !_open),
        ),
        Reveal(
          open: _open,
          child: RowWindow(
            count: count,
            shown: 10,
            itemBuilder: (i) => _row(points[i]),
          ),
        ),
      ],
    );
  }

  Widget _row(PrayerPoint point) => Padding(
        key: ValueKey(point.id),
        padding: const EdgeInsets.only(bottom: 12),
        child: NeuCard(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      point.title,
                      style: AppTextStyles.headlineSm
                          .copyWith(color: NeuColors.onSurface),
                    ),
                  ),
                  ItemMenuButton(
                    name: point.title,
                    onDelete: () => _delete(context, ref, point),
                  ),
                ],
              ),
              if (_prayedOn(point) case final prayedOn?)
                Text(prayedOn, style: _quiet),
              Row(
                children: [
                  Expanded(
                    child: Text('Answered ${formatShortDate(point.answeredAt!)}',
                        style: _quiet),
                  ),
                  QuietButton(
                    'Put back',
                    label: 'Put ${point.title} back',
                    onTap: () => trySave(
                        context,
                        () => ref
                            .read(prayerPointsProvider.notifier)
                            .setAnswered(point, false)),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}
