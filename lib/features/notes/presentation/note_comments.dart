import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../data/notes_providers.dart';
import '../domain/note_page.dart';
import 'note_format.dart';

/// The comments on a page, and a field for a new one.
class NoteComments extends ConsumerStatefulWidget {
  const NoteComments({
    super.key,
    required this.pageId,
    required this.quote,
    required this.onComment,
    this.openId,
  });

  final String pageId;

  /// The words that are selected in the page, which a new comment is about.
  final ValueNotifier<String> quote;
  final Future<void> Function(String text) onComment;

  /// The comment whose words the cursor is in.
  final String? openId;

  @override
  ConsumerState<NoteComments> createState() => _NoteCommentsState();
}

class _NoteCommentsState extends ConsumerState<NoteComments> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final comments = ref.watch(noteCommentsProvider(widget.pageId));
    final roots = [
      for (final comment in comments)
        if (comment.parentId == null) comment,
    ];
    final open = [...roots.where((c) => !c.resolved)]..sort((a, b) =>
        (a.id == widget.openId ? 0 : 1) - (b.id == widget.openId ? 0 : 1));
    final done = roots.where((c) => c.resolved).toList();
    Widget thread(NoteComment root) => _Thread(
          key: ValueKey(root.id),
          root: root,
          replies: [
            for (final comment in comments)
              if (comment.parentId == root.id) comment,
          ],
          highlighted: root.id == widget.openId,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder(
          valueListenable: widget.quote,
          builder: (context, quote, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (quote.isNotEmpty) _Quote(quote),
              _CommentField(
                hint: quote.isEmpty
                    ? 'Comment on this page'
                    : 'Comment on these words',
                onSend: widget.onComment,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: open.isEmpty && done.isEmpty
              ? Center(
                  child: Text(
                    'No comments yet.\nSelect words in the page to talk about them.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                )
              : ListView(
                  children: [
                    for (final root in open) thread(root),
                    if (done.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _showDone = !_showDone),
                        child: Text(_showDone
                            ? 'Hide what is done'
                            : 'Show what is done (${done.length})'),
                      ),
                    if (_showDone)
                      for (final root in done) thread(root),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(left: 10),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: NeuColors.tertiary, width: 3)),
        ),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodyMd
              .copyWith(color: NeuColors.onSurfaceVariant, fontSize: 13),
        ),
      );
}

class _CommentField extends StatefulWidget {
  const _CommentField({required this.hint, required this.onSend});

  final String hint;
  final Future<void> Function(String text) onSend;

  @override
  State<_CommentField> createState() => _CommentFieldState();
}

class _CommentFieldState extends State<_CommentField> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    await widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _text,
        minLines: 1,
        maxLines: 4,
        maxLength: 2000,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        decoration: InputDecoration(
          hintText: widget.hint,
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: NeuColors.surfaceContainerLowest,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none),
          suffixIcon: IconButton(
            icon: const Icon(Icons.send, size: 20),
            tooltip: 'Send comment',
            color: NeuColors.primary,
            onPressed: _send,
          ),
        ),
      );
}

class _Thread extends ConsumerWidget {
  const _Thread(
      {super.key,
      required this.root,
      required this.replies,
      required this.highlighted});

  final NoteComment root;
  final List<NoteComment> replies;
  final bool highlighted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(notesSyncProvider);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: NeuColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: highlighted ? NeuColors.tertiary : Colors.transparent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (root.quote.isNotEmpty) _Quote(root.quote),
          _Comment(root),
          for (final reply in replies) _Comment(reply),
          if (!root.resolved)
            _CommentField(
              hint: 'Reply',
              onSend: (text) async =>
                  sync?.comment(root.pageId, text, parentId: root.id),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: Icon(root.resolved ? Icons.undo : Icons.check, size: 18),
              label: Text(root.resolved ? 'Open again' : 'Mark as done'),
              onPressed: () =>
                  sync?.updateComment(root.id, {'resolved': !root.resolved}),
            ),
          ),
        ],
      ),
    );
  }
}

class _Comment extends ConsumerWidget {
  const _Comment(this.comment);

  final NoteComment comment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(pairProvider);
    final mine = comment.authorId == pair.me?.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PersonAvatar(comment.authorId),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${pair.nameOf(comment.authorId) ?? 'Someone'} · '
                  '${changedLabel(comment.createdAt)}',
                  style: AppTextStyles.bodyMd.copyWith(
                      fontSize: 12, color: NeuColors.onSurfaceVariant),
                ),
                SelectableText(comment.text,
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurface)),
              ],
            ),
          ),
          if (mine)
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 18),
              tooltip: 'Delete comment',
              color: NeuColors.onSurfaceVariant,
              onPressed: () async {
                if (await confirmDelete(context,
                    title: 'Delete comment',
                    message: comment.parentId == null
                        ? 'The replies go with it.'
                        : 'This cannot be undone.')) {
                  await ref
                      .read(notesSyncProvider)
                      ?.updateComment(comment.id, {'deleted': true});
                }
              },
            ),
        ],
      ),
    );
  }
}
