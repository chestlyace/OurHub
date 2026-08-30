import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/core/services/media_cache_service.dart';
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
                  ? _CachedImageTile(
                      imageUrl: entry.imageUrls[0],
                      width: double.infinity,
                      height: 200,
                      showDownload: !_isMine,
                      onTap: () => JournalImageViewer.show(
                        context,
                        imageUrls: entry.imageUrls,
                        initialIndex: 0,
                      ),
                    )
                  : SizedBox(
                      height: 140,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: entry.imageUrls.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => _CachedImageTile(
                          imageUrl: entry.imageUrls[i],
                          width: 140,
                          height: 140,
                          showDownload: !_isMine,
                          onTap: () => JournalImageViewer.show(
                            context,
                            imageUrls: entry.imageUrls,
                            initialIndex: i,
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

class _CachedImageTile extends ConsumerStatefulWidget {
  const _CachedImageTile({
    required this.imageUrl,
    required this.width,
    required this.height,
    required this.showDownload,
    required this.onTap,
  });

  final String imageUrl;
  final double width;
  final double height;
  final bool showDownload;
  final VoidCallback onTap;

  @override
  ConsumerState<_CachedImageTile> createState() => _CachedImageTileState();
}

class _CachedImageTileState extends ConsumerState<_CachedImageTile> {
  bool _isCached = false;
  bool _isDownloading = false;
  double _downloadProgress = 0;
  int? _fileSizeBytes;

  bool get _needsDownload =>
      widget.showDownload && !_isCached && !_isDownloading;

  @override
  void initState() {
    super.initState();
    _checkCache();
  }

  Future<void> _checkCache() async {
    final cache = ref.read(mediaCacheServiceProvider);
    final cached = await cache.isCached(widget.imageUrl);
    if (!mounted) return;
    if (cached) {
      setState(() => _isCached = true);
    } else {
      final size = await cache.getFileSize(widget.imageUrl);
      if (mounted) setState(() => _fileSizeBytes = size);
    }
  }

  Future<void> _download() async {
    final cache = ref.read(mediaCacheServiceProvider);
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
    });
    try {
      await cache.download(
        widget.imageUrl,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        _isCached = true;
        _isDownloading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                widget.imageUrl,
                width: widget.width,
                height: widget.height,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => NeuWell(
                  padding: EdgeInsets.all(widget.width == double.infinity ? 24 : 12),
                  child: Icon(
                    Icons.broken_image_rounded,
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ),
              if (_isDownloading)
                Container(
                  color: Colors.black45,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            value: _downloadProgress > 0 ? _downloadProgress : null,
                            color: Colors.white,
                          ),
                        ),
                        if (_downloadProgress > 0) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${(_downloadProgress * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_needsDownload)
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: _download,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.file_download_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          if (_fileSizeBytes != null) ...[
                            const SizedBox(width: 4),
                            Text(
                              formatFileSize(_fileSizeBytes),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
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
