import 'package:flutter/material.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

class JournalEntryCard extends StatelessWidget {
  const JournalEntryCard({
    super.key,
    required this.entry,
    this.onDelete,
  });

  final JournalEntry entry;
  final VoidCallback? onDelete;

  static const _moodIcons = {
    'happy': Icons.emoji_emotions_rounded,
    'calm': Icons.spa_rounded,
    'grateful': Icons.favorite_rounded,
    'excited': Icons.celebration_rounded,
    'reflective': Icons.auto_awesome_rounded,
  };

  Color get _accentColor {
    if (entry.authorFavoriteColor != null) {
      final hex = entry.authorFavoriteColor!.replaceFirst('#', '');
      if (hex.length == 6) {
        return Color(int.parse('FF$hex', radix: 16));
      }
    }
    return NeuColors.primary;
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(dt.year, dt.month, dt.day);
    final time =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    if (date == today) return 'Today $time';
    if (date == today.subtract(const Duration(days: 1))) {
      return 'Yesterday $time';
    }
    return '${dt.day}/${dt.month}/${dt.year} $time';
  }

  @override
  Widget build(BuildContext context) {
    final moodIcon = entry.mood != null ? _moodIcons[entry.mood] : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: NeuCard(
        padding: EdgeInsets.zero,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: _accentColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (moodIcon != null) ...[
                            Icon(moodIcon, size: 18, color: _accentColor),
                            const SizedBox(width: 6),
                          ],
                          if (entry.authorName != null)
                            Expanded(
                              child: Text(
                                entry.authorName!,
                                style: AppTextStyles.headlineSm
                                    .copyWith(color: _accentColor),
                              ),
                            )
                          else
                            const Spacer(),
                          Text(
                            _formatTimestamp(entry.createdAt),
                            style: AppTextStyles.labelCaps.copyWith(
                              color: NeuColors.onSurfaceVariant,
                            ),
                          ),
                          if (onDelete != null) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: onDelete,
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: NeuColors.error,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(entry.text, style: AppTextStyles.bodyLg),
                      if (entry.imageUrls.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 120,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: entry.imageUrls.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, i) => ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                entry.imageUrls[i],
                                height: 120,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => NeuWell(
                                  padding: const EdgeInsets.all(12),
                                  child: Icon(
                                    Icons.broken_image_rounded,
                                    color: NeuColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (entry.voiceUrl != null) ...[
                        const SizedBox(height: 12),
                        NeuWell(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.mic_rounded,
                                size: 18,
                                color: _accentColor,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Voice note',
                                style: AppTextStyles.labelCaps.copyWith(
                                  color: NeuColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
