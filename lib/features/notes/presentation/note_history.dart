import 'dart:async';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_message.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/try_save.dart';
import '../../../shared/dates.dart';
import '../data/notes_api.dart';
import '../data/notes_providers.dart';
import '../domain/note_edits.dart';
import '../domain/note_page.dart';
import '../../wallpapers/presentation/wallpaper_backdrop.dart';
import 'note_embeds.dart';
import 'note_format.dart';
import 'note_styles.dart';

/// Who changed a page and when, with a way back to each version.
class NoteHistory extends ConsumerStatefulWidget {
  const NoteHistory({super.key, required this.pageId, required this.onRestore});

  final String pageId;
  final ValueChanged<Delta> onRestore;

  @override
  ConsumerState<NoteHistory> createState() => _NoteHistoryState();
}

class _NoteHistoryState extends ConsumerState<NoteHistory> {
  late Future<List<NoteVersion>> _versions = _load();

  Future<List<NoteVersion>> _load() =>
      ref.read(notesApiProvider).history(widget.pageId);

  Timer? _reload;

  /// Looks again once nobody has written for a moment.
  void _onChanged() {
    _reload?.cancel();
    _reload = Timer(const Duration(seconds: 1), _look);
  }

  void _look() => setState(() {
        _versions = _load();
      });

  @override
  void dispose() {
    _reload?.cancel();
    super.dispose();
  }

  Future<void> _open(NoteVersion version, NoteVersion? older) async {
    ({String content, String previous})? found;
    await trySave(
        context,
        () async => found = await ref
            .read(notesApiProvider)
            .version(widget.pageId, version.rev, older?.rev));
    if (found case final found? when mounted) {
      final content = deltaFromJson(found.content);
      final restore = await Navigator.of(context, rootNavigator: true)
          .push<bool>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _VersionScreen(
          version: version,
          content: content,
          previous: deltaFromJson(found.previous),
        ),
      ));
      if (restore ?? false) widget.onRestore(content);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pair = ref.watch(pairProvider);
    ref.listen(noteProvider(widget.pageId), (_, now) => _onChanged());
    ref.listen(
        unsentNotesProvider
            .select((ids) => ids.valueOrNull?.contains(widget.pageId)),
        (_, now) => _onChanged());
    Widget message(String text, {bool retry = false}) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant)),
              if (retry)
                TextButton(
                  onPressed: _look,
                  child: const Text('Try again'),
                ),
            ],
          ),
        );
    return FutureBuilder(
      future: _versions,
      builder: (context, snapshot) {
        final versions = snapshot.data;
        if (versions == null) {
          if (snapshot.error case final error?
              when snapshot.connectionState == ConnectionState.done) {
            return message(errorMessage(error), retry: true);
          }
          return Semantics(
            label: 'Loading',
            child: const SkeletonLines(count: 6, gap: 24),
          );
        }
        if (versions.isEmpty) return message('Nothing was written here yet.');
        return FadeIn(
          child: ListView(
            children: [
              for (final (i, version) in versions.indexed)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: PersonAvatar(version.authorId, size: 28),
                  title: Text(
                    '${dueLabel(version.endedAt)}, ${formatTime(version.endedAt)}',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurface),
                  ),
                  subtitle: Text(
                    '${pair.nameOf(version.authorId) ?? 'Someone'}'
                    '${i == 0 ? ' · the latest' : ''}',
                    style: AppTextStyles.bodyMd.copyWith(
                        fontSize: 13, color: NeuColors.onSurfaceVariant),
                  ),
                  onTap: () => _open(version, versions.elementAtOrNull(i + 1)),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _VersionScreen extends ConsumerStatefulWidget {
  const _VersionScreen(
      {required this.version, required this.content, required this.previous});

  final NoteVersion version;
  final Delta content;
  final Delta previous;

  @override
  ConsumerState<_VersionScreen> createState() => _VersionScreenState();
}

class _VersionScreenState extends ConsumerState<_VersionScreen> {
  late final _controller = QuillController(
    document:
        Document.fromDelta(markedChanges(widget.previous, widget.content)),
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: true,
  );
  final _focus = FocusNode();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pair = ref.watch(pairProvider);
    final author = widget.version.authorId;
    final name = author == pair.me?.id ? 'you' : pair.nameOf(author) ?? 'someone';
    final at = widget.version.endedAt;
    return WallpaperBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: NeuColors.background,
          title: Text('${dueLabel(at)}, ${formatTime(at)}',
              style: AppTextStyles.headlineSm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Bring back'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                'Green is what $name added, red is what $name removed.',
                style: AppTextStyles.bodyMd
                    .copyWith(color: NeuColors.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: QuillEditor(
                    controller: _controller,
                    focusNode: _focus,
                    scrollController: _scroll,
                    config: QuillEditorConfig(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                      showCursor: false,
                      customStyles: noteStyles(context),
                      customStyleBuilder: (attribute) =>
                          noteTextStyle(attribute, openComments: const {}),
                      embedBuilders: noteEmbeds(),
                      checkBoxReadOnly: true,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
