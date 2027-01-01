import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../domain/chat_message.dart';
import 'emoji_text.dart';
import 'message_bubble.dart';

const _emojis = ['❤️', '😂', '😮', '😢', '🙏', '👍'];

/// What the user chose to do with a message.
sealed class MessageAction {}

class ReactAction extends MessageAction {
  ReactAction(this.emoji);

  /// Null takes the reaction back.
  final String? emoji;
}

class ReplyAction extends MessageAction {}

class CopyAction extends MessageAction {}

class EditAction extends MessageAction {}

class RetryAction extends MessageAction {}

class DeleteAction extends MessageAction {}

/// A message with everything that can be done with it: swipe to reply, press
/// and hold or right-click for more, and buttons beside it under the mouse.
class MessageTile extends ConsumerStatefulWidget {
  const MessageTile({
    super.key,
    required this.message,
    required this.myId,
    required this.highlighted,
    required this.onAction,
    required this.onQuoteTap,
  });

  final ChatMessage message;
  final int myId;
  final bool highlighted;
  final void Function(MessageAction action) onAction;
  final VoidCallback onQuoteTap;

  @override
  ConsumerState<MessageTile> createState() => _MessageTileState();
}

class _MessageTileState extends ConsumerState<MessageTile> {
  static const _replyDistance = 56.0;

  double _drag = 0;
  bool _dragging = false;
  bool _hovered = false;

  bool get _isMine => widget.message.authorId == widget.myId;

  Future<void> _showActions([Offset? at]) async {
    final content = _ActionList(
      message: widget.message,
      myId: widget.myId,
    );
    final action = at == null
        ? await showModalBottomSheet<MessageAction>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            backgroundColor: NeuColors.surfaceContainerLow,
            builder: (_) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                child: content,
              ),
            ),
          )
        : await showDialog<MessageAction>(
            context: context,
            barrierColor: Colors.transparent,
            builder: (_) => CustomSingleChildLayout(
              delegate: _MenuPosition(at),
              child: Material(
                color: NeuColors.surfaceContainerLow,
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(8),
                  child: content,
                ),
              ),
            ),
          );
    if (action != null && mounted) widget.onAction(action);
  }

  void _endDrag() {
    final reply = _drag >= _replyDistance;
    setState(() {
      _drag = 0;
      _dragging = false;
    });
    if (reply) widget.onAction(ReplyAction());
  }

  void _updateDrag(DragUpdateDetails details) {
    final before = _drag;
    setState(() {
      _dragging = true;
      _drag = (_drag + details.delta.dx).clamp(0, _replyDistance + 12);
    });
    if (before < _replyDistance && _drag >= _replyDistance) {
      HapticFeedback.lightImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final bubble = GestureDetector(
      onLongPress: _showActions,
      onSecondaryTapUp: (tap) => _showActions(tap.globalPosition),
      child: MessageBubble(
        message: widget.message,
        isMine: _isMine,
        onQuoteTap: widget.onQuoteTap,
        onRetry: () => widget.onAction(RetryAction()),
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        // Not with a mouse, where dragging means something else.
        supportedDevices: const {PointerDeviceKind.touch},
        onHorizontalDragUpdate: _updateDrag,
        onHorizontalDragEnd: (_) => _endDrag(),
        onHorizontalDragCancel: _endDrag,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          color: NeuColors.primary
              .withValues(alpha: widget.highlighted ? 0.14 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (_drag > 0)
                Opacity(
                  opacity: (_drag / _replyDistance).clamp(0, 1),
                  child: const Icon(Icons.reply, color: NeuColors.primary),
                ),
              AnimatedContainer(
                duration: _dragging || still
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(_drag, 0, 0),
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    textDirection:
                        _isMine ? TextDirection.rtl : TextDirection.ltr,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide
                              ? (constraints.maxWidth - 80).clamp(0, 480)
                              : constraints.maxWidth * 0.78,
                        ),
                        child: Directionality(
                            textDirection: TextDirection.ltr, child: bubble),
                      ),
                      if (_hovered && wide) ...[
                        IconButton(
                          onPressed: () => widget.onAction(ReplyAction()),
                          tooltip: 'Reply',
                          iconSize: 18,
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.reply),
                        ),
                        Builder(
                          builder: (context) => IconButton(
                            onPressed: () {
                              final box =
                                  context.findRenderObject()! as RenderBox;
                              _showActions(box.localToGlobal(
                                  box.size.bottomCenter(Offset.zero)));
                            },
                            tooltip: 'More',
                            iconSize: 18,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.more_horiz),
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

class _ActionList extends StatelessWidget {
  const _ActionList({required this.message, required this.myId});

  final ChatMessage message;
  final int myId;

  @override
  Widget build(BuildContext context) {
    final mine = message.authorId == myId;
    final refused = message.sendError != null;
    final myReaction = message.reactions[myId];
    void choose(MessageAction action) => Navigator.pop(context, action);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!refused)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final emoji in _emojis)
                InkResponse(
                  onTap: () => choose(
                      ReactAction(emoji == myReaction ? null : emoji)),
                  radius: 24,
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: emoji == myReaction
                          ? NeuColors.surfaceContainerHighest
                          : null,
                    ),
                    child: EmojiText(emoji, style: const TextStyle(fontSize: 22)),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 4),
        if (refused)
          _item(Icons.refresh, 'Try again', () => choose(RetryAction()))
        else
          _item(Icons.reply, 'Reply', () => choose(ReplyAction())),
        if (message.text.isNotEmpty)
          _item(Icons.copy, 'Copy', () => choose(CopyAction())),
        if (mine && !refused && message.text.isNotEmpty)
          _item(Icons.edit_outlined, 'Edit', () => choose(EditAction())),
        if (mine)
          _item(Icons.delete_outline, 'Delete', () => choose(DeleteAction()),
              color: NeuColors.error),
      ],
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onTap,
          {Color color = NeuColors.onSurface}) =>
      ListTile(
        dense: true,
        leading: Icon(icon, color: color, size: 20),
        title: Text(label, style: AppTextStyles.bodyMd.copyWith(color: color)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: onTap,
      );
}

/// Opens the menu at the pointer, moved as far as needed to fit the window.
class _MenuPosition extends SingleChildLayoutDelegate {
  _MenuPosition(this.at);

  final Offset at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: 272,
        maxHeight: constraints.maxHeight - 16,
      );

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
        at.dx.clamp(8, (size.width - child.width - 8).clamp(8, double.infinity)),
        at.dy.clamp(
            8, (size.height - child.height - 8).clamp(8, double.infinity)),
      );

  @override
  bool shouldRelayout(_MenuPosition old) => old.at != at;
}
