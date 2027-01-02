import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/couple_provider.dart';
import '../../../../shared/theme/app_theme.dart';
import '../../data/chat_providers.dart';
import '../../domain/chat_message.dart';
import '../../domain/describe.dart';
import '../../domain/moods.dart';
import '../../../../shared/dates.dart';
import '../../../../shared/widgets/avatar.dart';
import 'chat_photos.dart';
import 'emoji_text.dart';
import 'voice_note.dart';

TextStyle get _meta => AppTextStyles.labelCaps.copyWith(
  fontSize: 11,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  color: NeuColors.onSurfaceVariant,
);

/// What one message looks like, without what can be done with it.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.onQuoteTap,
    this.onRetry,
  });

  final ChatMessage message;
  final bool isMine;
  final VoidCallback? onQuoteTap;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorite = isMine
        ? ref.watch(currentUserProvider.select((user) => user?.favoriteColor))
        : message.authorColor;
    final color = favoriteInk(favorite);
    final mood = moods[message.mood];
    final hasMedia = message.imageRefs.isNotEmpty || message.voiceRef != null;
    final meta = _Meta(message: message, isMine: isMine);

    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mood != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(mood.icon, size: 14, color: color),
                const SizedBox(width: 4),
                Text(mood.label, style: _meta.copyWith(color: color)),
              ],
            ),
          ),
        if (message.replyToId case final id?)
          _Quote(messageId: id, onTap: onQuoteTap),
        if (message.imageRefs.isNotEmpty) MessagePhotos(message: message),
        if (message.voiceRef != null)
          SizedBox(
            width: 260,
            child: VoiceNote(message: message, color: color),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 3, 8, 3),
          child: message.text.isEmpty
              ? Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: meta,
                )
              : Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 10,
                  children: [
                    EmojiText(
                      message.text,
                      style: AppTextStyles.bodyLg
                          .copyWith(fontSize: 16, height: 22 / 16),
                    ),
                    meta,
                  ],
                ),
        ),
      ],
    );
    // So that the quote and the time use the width of the longest line.
    if (!hasMedia && message.replyToId != null) {
      content = IntrinsicWidth(child: content);
    }

    return Column(
      crossAxisAlignment:
          isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isMine
                ? Color.alphaBlend(
                    favoriteColor(favorite).withValues(alpha: 0.2),
                    NeuColors.background)
                : NeuColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
          ),
          child: content,
        ),
        if (message.reactions.isNotEmpty)
          Transform.translate(
            offset: const Offset(0, -6),
            child: _Reactions(emojis: message.reactions.values.toList()),
          ),
        if (message.sendError case final reason?)
          GestureDetector(
            onTap: onRetry,
            child: Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: NeuColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Not sent. Tap to try again.\n$reason',
                textAlign: TextAlign.end,
                style: _meta.copyWith(color: NeuColors.error),
              ),
            ),
          ),
      ],
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.message, required this.isMine});

  final ChatMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${message.editedAt == null ? '' : 'edited '}'
            '${formatTime(message.createdAt)}',
            style: _meta,
          ),
          if (isMine) ...[
            const SizedBox(width: 4),
            _Ticks(message: message),
          ],
        ],
      );
}

class _Ticks extends ConsumerWidget {
  const _Ticks({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = message.id;
    final (icon, label, color) = ref.watch(partnerReceiptProvider.select((r) {
      final receipt = r.valueOrNull ?? const Receipt();
      if (message.sendError != null) {
        return (Icons.error_outline, 'Not sent', NeuColors.error);
      }
      if (id == null) {
        return (Icons.schedule, 'Waiting to send', NeuColors.onSurfaceVariant);
      }
      if (receipt.readId >= id) {
        return (Icons.done_all, 'Read', NeuColors.primaryContainer);
      }
      if (receipt.deliveredId >= id) {
        return (Icons.done_all, 'Delivered', NeuColors.onSurfaceVariant);
      }
      return (Icons.done, 'Sent', NeuColors.onSurfaceVariant);
    }));
    return Icon(icon, size: 15, color: color, semanticLabel: label);
  }
}

class _Reactions extends StatelessWidget {
  const _Reactions({required this.emojis});

  final List<String> emojis;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 10),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: NeuColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: NeuColors.surfaceContainerHigh),
        ),
        child: EmojiText(emojis.toSet().join(' '),
            style: const TextStyle(fontSize: 13)),
      );
}

class _Quote extends ConsumerWidget {
  const _Quote({required this.messageId, this.onTap});

  final int messageId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quoted = ref.watch(chatMessageProvider(messageId)).valueOrNull;
    return QuotedMessage(
      // Further back than this device has loaded, or deleted.
      text: quoted == null ? 'Earlier message' : describe(quoted),
      color: favoriteInk(quoted?.authorColor),
      onTap: onTap,
    );
  }
}

/// One line of another message. Always equally high, whatever it contains.
class QuotedMessage extends StatelessWidget {
  const QuotedMessage({
    super.key,
    required this.text,
    required this.color,
    this.onTap,
  });

  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
          child: Container(
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 3)),
            ),
            child: EmojiText(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMd
                  .copyWith(fontSize: 13, color: NeuColors.onSurfaceVariant),
            ),
          ),
        ),
      );
}
