import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../journal/presentation/widgets/chat_photos.dart';
import '../../journal/presentation/widgets/photo_viewer.dart';
import '../data/notes_providers.dart';
import '../domain/note_page.dart';
import 'note_format.dart';

/// What can stand in a page's text besides characters.
List<EmbedBuilder> noteEmbeds({
  void Function(int offset)? onTask,
  void Function(String pageId)? onPage,
}) =>
    [
      _Inline(NoteEmbed.person,
          (data, offset) => _PersonChip(int.tryParse(data), () => onTask?.call(offset))),
      _Inline(NoteEmbed.due,
          (data, offset) => _DueChip(data, () => onTask?.call(offset))),
      _Inline(NoteEmbed.page,
          (data, _) => _PageLink(data, () => onPage?.call(data))),
      const _Photo(),
    ];

class _Inline extends EmbedBuilder {
  const _Inline(this.key, this.builder);

  @override
  final String key;
  final Widget Function(String data, int offset) builder;

  @override
  bool get expanded => false;

  @override
  WidgetSpan buildWidgetSpan(Widget widget) =>
      WidgetSpan(alignment: PlaceholderAlignment.middle, child: widget);

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: builder('${embedContext.node.value.data}',
            embedContext.node.documentOffset),
      );
}

class _Photo extends EmbedBuilder {
  const _Photo();

  @override
  String get key => NoteEmbed.image;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final photo = '${embedContext.node.value.data}';
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          // The size isn't known before it is loaded, and nothing may jump.
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: ChatPhoto(
              photoRef: photo,
              onTap: () =>
                  PhotoViewer.show(context, photos: [photo], initialIndex: 0),
            ),
          ),
        ),
      ),
    );
  }
}

class _PersonChip extends ConsumerWidget {
  const _PersonChip(this.userId, this.onTap);

  final int? userId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(pairProvider);
    return _Tag(
      label: pair.nameOf(userId) ?? 'Someone',
      color: pair.colorOf(userId),
      icon: Icons.person_outline,
      onTap: onTap,
    );
  }
}

class _DueChip extends StatelessWidget {
  const _DueChip(this.due, this.onTap);

  final String due;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(due);
    return _Tag(
      label: date == null ? due : dueLabel(date, hasTime: due.length > 10),
      color: date != null && daysUntil(date) < 0
          ? NeuColors.error
          : NeuColors.tertiary,
      icon: Icons.event_outlined,
      onTap: onTap,
    );
  }
}

class _PageLink extends ConsumerWidget {
  const _PageLink(this.pageId, this.onTap);

  final String pageId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(noteProvider(pageId));
    final gone = page == null || page.props.deleted;
    return _Tag(
      label: gone ? 'Deleted page' : page.title,
      color: gone ? NeuColors.onSurfaceVariant : NeuColors.primary,
      icon: noteIcon(page?.props.kind ?? ''),
      onTap: gone ? null : onTap,
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(
      {required this.label,
      required this.color,
      required this.icon,
      required this.onTap});

  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: GestureDetector(
          onTap: onTap,
          child: MouseRegion(
            cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 220),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: color),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMd
                          .copyWith(fontSize: 13, color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
