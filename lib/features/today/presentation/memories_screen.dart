import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../journal/domain/chat_message.dart';
import '../../journal/domain/moods.dart';
import '../../journal/presentation/widgets/chat_photos.dart';
import '../../journal/presentation/widgets/voice_note.dart';
import '../../notes/presentation/note_format.dart' show pairProvider;
import '../data/today_providers.dart';
import 'mood_month.dart';

/// "1 year ago" or "3 years ago".
String yearsAgo(DateTime time, {DateTime? now}) {
  final years = (now ?? DateTime.now()).year - time.toLocal().year;
  return years == 1 ? '1 year ago' : '$years years ago';
}

/// This day in earlier years, and the moods of a month.
class MemoriesScreen extends ConsumerWidget {
  const MemoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      title: 'Memories',
      isTab: false,
      onRefresh: () {
        ref.invalidate(moodsProvider);
        return ref.refresh(memoriesProvider.future);
      },
      slivers: [
        const SliverToBoxAdapter(child: SectionTitle('On this day')),
        SliverLoaded(
          value: ref.watch(memoriesProvider),
          failed: 'Couldn’t load your memories',
          onRetry: () => ref.invalidate(memoriesProvider),
          builder: (context, memories) => memories.isEmpty
              ? const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.auto_stories_outlined,
                    text: 'What you two write today will be here next year.',
                  ),
                )
              : SliverList.separated(
                  itemCount: memories.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, i) => _Memory(memories[i]),
                ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
      right: const [
        SliverToBoxAdapter(child: SectionTitle('Moods')),
        SliverToBoxAdapter(child: MoodMonth()),
      ],
    );
  }
}

class _Memory extends ConsumerWidget {
  const _Memory(this.message);

  final ChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mood = moods[message.mood];
    return NeuCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Avatar(
                  name: message.authorName,
                  color: message.authorColor,
                  photo: ref.watch(pairProvider).byId(message.authorId)?.photo,
                  radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${message.authorName ?? 'Partner'}, '
                  '${yearsAgo(message.createdAt)}',
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant),
                ),
              ),
              if (mood != null)
                Icon(mood.icon,
                    size: 20,
                    color: NeuColors.tertiary,
                    semanticLabel: mood.label),
            ],
          ),
          if (message.imageRefs.isNotEmpty) ...[
            const SizedBox(height: 12),
            MessagePhotos(message: message),
          ],
          if (message.voiceRef != null) ...[
            const SizedBox(height: 12),
            VoiceNote(
                message: message, color: favoriteInk(message.authorColor)),
          ],
          if (message.text.isNotEmpty) ...[
            const SizedBox(height: 12),
            SelectableText(message.text,
                style:
                    AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface)),
          ],
        ],
      ),
    );
  }
}
