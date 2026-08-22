import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';
import 'package:ourhub/features/journal/presentation/widgets/journal_image_viewer.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import 'voice_note_player.dart';

class JournalEntryCard extends StatelessWidget {
  const JournalEntryCard({
    super.key,
    required this.entry,
    required this.currentUserId,
    this.onDelete,
    this.onEdit,
  });

  final JournalEntry entry;
  final int currentUserId;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  bool get _isMine => entry.authorId == currentUserId;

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
    final gmt1 = dt.add(const Duration(hours: 1));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(gmt1.year, gmt1.month, gmt1.day);
    final time =
        '${gmt1.hour.toString().padLeft(2, '0')}:${gmt1.minute.toString().padLeft(2, '0')}';

    if (date == today) return time;
    if (date == today.subtract(const Duration(days: 1))) return 'Yesterday $time';
    return '${gmt1.day}/${gmt1.month}/${gmt1.year} $time';
  }

  void _showContextMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: NeuColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.copy_rounded, size: 20),
                title: Text('Copy', style: AppTextStyles.bodyMd),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: entry.text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Copied to clipboard')),
                  );
                },
              ),
              if (_isMine && onEdit != null)
                ListTile(
                  leading: const Icon(Icons.edit_rounded, size: 20),
                  title: Text('Edit', style: AppTextStyles.bodyMd),
                  onTap: () {
                    Navigator.pop(ctx);
                    onEdit?.call();
                  },
                ),
              if (_isMine && onDelete != null)
                ListTile(
                  leading: Icon(Icons.delete_outline_rounded,
                      size: 20, color: NeuColors.error),
                  title: Text('Delete',
                      style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    onDelete?.call();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final moodIcon = entry.mood != null ? _moodIcons[entry.mood] : null;

    final bubble = GestureDetector(
      onLongPress: () => _showContextMenu(context),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _isMine
              ? _accentColor.withValues(alpha: 0.15)
              : NeuColors.surfaceContainerHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(_isMine ? 18 : 4),
            bottomRight: Radius.circular(_isMine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (entry.authorName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  entry.authorName!,
                  style: AppTextStyles.labelCaps.copyWith(
                    color: _accentColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (moodIcon != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Icon(moodIcon, size: 18, color: _accentColor),
              ),
            if (entry.text.isNotEmpty) Text(entry.text, style: AppTextStyles.bodyLg),
            if (entry.voiceUrl != null && entry.voiceUrl!.isNotEmpty) ...[
              const SizedBox(height: 4),
              VoiceNotePlayer(
                voiceUrl: entry.voiceUrl!,
                accentColor: _accentColor,
              ),
            ],
            if (entry.imageUrls.isNotEmpty) ...[
              const SizedBox(height: 8),
              entry.imageUrls.length == 1
                  ? GestureDetector(
                      onTap: () => JournalImageViewer.show(
                        context,
                        imageUrls: entry.imageUrls,
                        initialIndex: 0,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          entry.imageUrls[0],
                          width: double.infinity,
                          height: 200,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => NeuWell(
                            padding: const EdgeInsets.all(24),
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: NeuColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    )
                  : SizedBox(
                      height: 140,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: entry.imageUrls.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => GestureDetector(
                          onTap: () => JournalImageViewer.show(
                            context,
                            imageUrls: entry.imageUrls,
                            initialIndex: i,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              entry.imageUrls[i],
                              height: 140,
                              width: 140,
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
                    ),
            ],
            Align(
              alignment: _isMine ? Alignment.centerRight : Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _formatTimestamp(entry.createdAt),
                  style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant.withValues(alpha: 0.7),
                    fontSize: 10,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Align(
      alignment: _isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          left: _isMine ? 48 : 16,
          right: _isMine ? 16 : 48,
          top: 4,
          bottom: 4,
        ),
        child: bubble,
      ),
    );
  }
}
