import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/neu_well.dart';
import '../../../../shared/widgets/streak_calendar_sheet.dart';
import '../../data/chat_providers.dart';
import 'chat_photos.dart';

/// Lets the user choose a day to go to, or returns null.
Future<DateTime?> pickDay(BuildContext context) => showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Jump to a date',
    );

/// The streak, the photos and the way to a date. Beside the conversation in a
/// wide window, and over it otherwise.
class ChatPanel extends ConsumerWidget {
  const ChatPanel({super.key, required this.onDay, required this.onPhoto});

  final void Function(DateTime day) onDay;
  final void Function(int messageId) onPhoto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = ref.watch(journalStreakProvider).valueOrNull;
    final photos = ref.watch(chatPhotosProvider).valueOrNull ?? const [];
    final title =
        AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface);
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        Text(
          streak == null ? 'Streak' : '${streak.currentStreak}-day streak',
          style: title,
        ),
        const SizedBox(height: 8),
        StreakCalendarView(
          // Loads again when the streak grows.
          key: ValueKey(streak?.currentStreak),
          load: ref.watch(chatApiProvider).streakCalendar,
        ),
        const SizedBox(height: 24),
        Text('Jump to a date', style: title),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () async {
            final day = await pickDay(context);
            if (day != null) onDay(day);
          },
          child: NeuWell(
            borderRadius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.calendar_today, size: 18),
                const SizedBox(width: 12),
                Text('Choose a day',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Photos', style: title),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            primary: false,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            children: [
              for (final message in photos)
                for (final photo in message.imageRefs)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ChatPhoto(
                      key: ValueKey('${message.localId} $photo'),
                      photoRef: photo,
                      onTap: () => onPhoto(message.id!),
                    ),
                  ),
            ],
          ),
        ],
      ],
    );
  }
}
