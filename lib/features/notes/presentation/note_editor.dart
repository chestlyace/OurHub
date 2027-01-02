// The editor's way to draw the front of a line and see keys is experimental.
// ignore_for_file: experimental_member_use

import 'dart:async';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../routing/app_lock.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/neu_progress_bar.dart';
import '../../../shared/widgets/try_save.dart';
import '../../journal/data/chat_providers.dart';
import '../../journal/data/photo_picker.dart';
import '../data/notes_providers.dart';
import '../data/notes_sync.dart';
import '../domain/note_edits.dart';
import '../domain/note_page.dart';
import '../domain/note_templates.dart';
import 'note_comments.dart';
import 'note_cursor.dart';
import 'note_embeds.dart';
import 'note_format.dart';
import 'note_history.dart';
import 'note_menu.dart';
import 'note_session.dart';
import 'note_sheets.dart';
import 'note_styles.dart';

enum _Panel { comments, history }

/// A page that both can write in. There is no save button: everything is kept
/// as it is typed.
class NoteEditor extends ConsumerStatefulWidget {
  const NoteEditor({
    super.key,
    required this.pageId,
    required this.onOpen,
    this.onClose,
  });

  final String pageId;

  /// Opens another page.
  final ValueChanged<String> onOpen;

  /// Shown as a back button. Also called once the page is deleted here.
  final VoidCallback? onClose;

  @override
  ConsumerState<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends ConsumerState<NoteEditor> {
  /// From this width on, comments and history are beside the text.
  static const _panelBeside = 680.0;
  static const _panelOpen = 900.0;
  static const _textWidth = 720.0;

  /// Below the text, so there is room for the menu.
  static const _roomBelow = NoteCommandMenu.maxHeight + 40;

  final _editorKey = GlobalKey<EditorState>();
  final _textKey = GlobalKey();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _dropAt = ValueNotifier<int?>(null);
  final _quote = ValueNotifier('');

  NoteSession? _session;

  /// The task whose handle is held, which others may move meanwhile.
  NoteLineMark? _held;
  VoidCallback? _unfollowDrop;

  late final ValueListenable<bool> _inUse;
  bool _visible = true;

  _Panel? _panel;
  bool _panelChosen = false;

  /// The comment whose words the cursor is in.
  String? _commentId;

  String? _menuQuery;
  int _menuIndex = 0;
  Offset _menuAt = Offset.zero;
  int? _menuClosedAt;

  Timer? _tellTimer;
  Json? _told;
  late final NotesConnection _connection;

  QuillController get _controller => _session!.controller;

  @override
  void initState() {
    super.initState();
    _connection = ref.read(notePresenceProvider.notifier);
    _inUse = ref.read(appLockProvider).inUse..addListener(_onUseChanged);
    _focus.addListener(_tell);
    ref.listenManual(
      notesSyncProvider,
      (_, sync) => _open(sync),
      fireImmediately: true,
    );
    ref.listenManual(notePresenceProvider, (_, _) => _placePartner());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = Visibility.of(context);
    _tell();
  }

  @override
  void dispose() {
    _tellTimer?.cancel();
    _inUse.removeListener(_onUseChanged);
    final connection = _connection, told = _told;
    // Another page may have been opened in its place.
    if (told != null && connection.mounted) connection.left(widget.pageId);
    _letGo();
    _session?.controller.removeListener(_onTyped);
    _session?.dispose();
    _focus.dispose();
    _scroll.dispose();
    _dropAt.dispose();
    _quote.dispose();
    super.dispose();
  }

  Future<void> _open(NotesSync? sync) async {
    _letGo();
    _session?.controller.removeListener(_onTyped);
    _session?.dispose();
    _session = null;
    if (sync == null) return;
    var view = await sync.store.view(widget.pageId);
    if (view == null) {
      // Not on this device yet.
      if (mounted) setState(() {});
      // Ends without one when the user signs out.
      await for (final _ in sync.store.watchState(widget.pageId)) {
        break;
      }
      if (!mounted) return;
      view = await sync.store.view(widget.pageId);
    }
    if (!mounted || view == null || ref.read(notesSyncProvider) != sync) return;
    final session = NoteSession(sync, widget.pageId, view);
    session.controller
      ..updateSelection(
        TextSelection.collapsed(offset: session.controller.document.length - 1),
        ChangeSource.local,
      )
      ..addListener(_onTyped);
    session.addListener(_tell);
    setState(() => _session = session);
    _placePartner();
    _tell();
  }

  // ---- The partner ----

  void _placePartner() {
    final presence = ref.read(notePresenceProvider);
    _session?.setPartner(
      presence.page == widget.pageId
          ? (base: presence.base, extent: presence.extent)
          : null,
      presence.rev,
    );
  }

  void _onUseChanged() {
    if (!_inUse.value) unawaited(_session?.save());
    _tell();
  }

  /// Tells the partner where the user is, a few times a second at most.
  void _tell() => _tellTimer ??= Timer(const Duration(milliseconds: 120), () {
    _tellTimer = null;
    final session = _session;
    if (!mounted || !_connection.mounted || session == null) return;
    Json? here;
    if (_visible && _inUse.value) {
      final rev = session.settledAt;
      final selection = session.controller.selection;
      if (!_focus.hasFocus) {
        here = {'page': widget.pageId, 'base': -1, 'extent': -1, 'rev': 0};
      } else if (rev == null) {
        // Positions mean nothing to the partner until they have the text.
        return;
      } else {
        here = {
          'page': widget.pageId,
          'base': selection.baseOffset,
          'extent': selection.extentOffset,
          'rev': rev,
        };
      }
    }
    if ('$here' == '$_told') return;
    _told = here;
    _connection.show(here);
  });

  // ---- Typing ----

  void _onTyped() {
    _tell();
    final selection = _controller.selection;
    final document = _controller.document;
    _quote.value = selection.isCollapsed
        ? ''
        : cleanText(
            document
                .getPlainText(selection.start, selection.end - selection.start)
                .replaceAll(Embed.kObjectReplacementCharacter, ''),
          ).trim();

    final open = _openComments;
    final comment = document
        .collectStyle(selection.start, 0)
        .attributes
        .keys
        .map(NoteComment.idOf)
        .where(open.contains)
        .firstOrNull;
    if (comment != _commentId) setState(() => _commentId = comment);
    _updateMenu();
  }

  Set<String> get _openComments => {
    for (final comment in ref.read(noteCommentsProvider(widget.pageId)))
      if (comment.parentId == null && !comment.resolved) comment.id,
  };

  // ---- The menu that `/` opens ----

  static final _menuPattern = RegExp(r'^/([\w ]*)$');

  void _updateMenu() {
    final selection = _controller.selection;
    final found = _controller.document.queryChild(selection.start);
    final line = found.node;
    String? query;
    if (selection.isCollapsed && _focus.hasFocus && line is Line) {
      final text = line.toPlainText().replaceFirst('\n', '');
      if (found.offset == text.length) {
        query = _menuPattern.firstMatch(text)?.group(1);
      }
    }
    final start = selection.start - found.offset;
    if (query == null) {
      _menuClosedAt = null;
    } else if (_menuClosedAt == start || _matching(query).isEmpty) {
      query = null;
    }
    if (query == _menuQuery) return;
    setState(() {
      _menuQuery = query;
      _menuIndex = 0;
    });
    // The line has its place only after the next frame.
    if (query != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _placeMenu());
    }
  }

  void _placeMenu() {
    final editor = _editorKey.currentState?.renderEditor;
    final box = _textKey.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || _menuQuery == null || editor == null || box == null) return;
    final caret = editor.getLocalRectForCaret(_controller.selection.extent);
    final at = editor.localToGlobal(caret.bottomLeft, ancestor: box);
    setState(
      () => _menuAt = Offset(
        at.dx.clamp(0, (box.size.width - NoteCommandMenu.width).clamp(0, 9999)),
        at.dy + 6,
      ),
    );
    _revealMenu(editor.localToGlobal(caret.bottomLeft).dy);
  }

  /// Scrolls when the menu would open below the visible part.
  void _revealMenu(double top) {
    final view =
        _scroll.position.context.notificationContext?.findRenderObject()
            as RenderBox?;
    if (view == null) return;
    final height = (_matching(_menuQuery!).length * 44.0 + 14).clamp(
      0,
      NoteCommandMenu.maxHeight,
    );
    final hidden =
        top + height - view.localToGlobal(Offset(0, view.size.height)).dy;
    if (hidden > 0) {
      // Jumps when there is no time to move.
      _scroll.position.moveTo(
        (_scroll.offset + hidden).clamp(0, _scroll.position.maxScrollExtent),
        duration: Motion.of(context, Motion.open),
        curve: Motion.curve,
      );
    }
  }

  List<NoteCommand> _matching(String query) => [
    for (final c in _commands)
      if (c.matches(query)) c,
  ];

  late final _commands = [
    NoteCommand(
      'Task',
      Icons.check_box_outlined,
      () => _toggle(Attribute.unchecked),
      words: 'todo checkbox milestone',
    ),
    NoteCommand(
      'Heading',
      Icons.title,
      () => _toggle(Attribute.h2),
      words: 'title',
    ),
    NoteCommand(
      'Small heading',
      Icons.text_fields,
      () => _toggle(Attribute.h3),
    ),
    NoteCommand(
      'List',
      Icons.format_list_bulleted,
      () => _toggle(Attribute.ul),
      words: 'bullet points',
    ),
    NoteCommand(
      'Numbered list',
      Icons.format_list_numbered,
      () => _toggle(Attribute.ol),
    ),
    NoteCommand(
      'Photo',
      Icons.photo_outlined,
      _addPhoto,
      words: 'image picture',
    ),
    NoteCommand('Link to a page', Icons.link, _addPageLink),
    NoteCommand(
      'Quote',
      Icons.format_quote,
      () => _toggle(Attribute.blockQuote),
      words: 'verse',
    ),
  ];

  void _choose(NoteCommand command) {
    final end = _controller.selection.start;
    final start = end - _menuQuery!.length - 1;
    _controller.replaceText(
      start,
      end - start,
      '',
      TextSelection.collapsed(offset: start),
    );
    setState(() => _menuQuery = null);
    command.run();
  }

  KeyEventResult? _onKey(KeyEvent event, Node? _) {
    final query = _menuQuery;
    if (query == null || event is KeyUpEvent) return null;
    final commands = _matching(query);
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        setState(() => _menuIndex = (_menuIndex + 1) % commands.length);
      case LogicalKeyboardKey.arrowUp:
        setState(() => _menuIndex = (_menuIndex - 1) % commands.length);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.tab:
        _choose(commands[_menuIndex]);
      case LogicalKeyboardKey.escape:
        setState(() {
          _menuClosedAt = _controller.selection.start - query.length - 1;
          _menuQuery = null;
        });
      default:
        return null;
    }
    return KeyEventResult.handled;
  }

  // ---- Changing the page ----

  void _toggle(Attribute attribute) {
    final now = _controller.getSelectionStyle().attributes[attribute.key];
    final on =
        now?.value == attribute.value ||
        attribute == Attribute.unchecked && now?.value == 'checked';
    _controller.formatSelection(
      on ? Attribute.clone(attribute, null) : attribute,
    );
    _focus.requestFocus();
  }

  Future<void> _addPhoto() async {
    final session = _session!;
    final photos = <String>[];
    await trySave(context, () async {
      for (final photo in await ref.read(photoPickerProvider).choose()) {
        photos.add(await session.sync.addPhoto(photo));
      }
    });
    if (photos.isEmpty || !mounted) return;
    // A photo has its line to itself.
    final at = _controller.selection.start;
    final line = lineAt(session.content, at);
    final change = Delta()..retain(at);
    if (at > line.offset) {
      change.insert('\n', line.attributes.isEmpty ? null : line.attributes);
    }
    for (final photo in photos) {
      change
        ..insert({NoteEmbed.image: photo})
        ..insert('\n');
    }
    session.apply(change);
  }

  Future<void> _addPageLink() async {
    final page = await showPagePicker(context, except: widget.pageId);
    if (page == null || !mounted) return;
    final at = _controller.selection.start;
    _controller.replaceText(
      at,
      0,
      Embeddable(NoteEmbed.page, page.id),
      TextSelection.collapsed(offset: at + 1),
    );
    _focus.requestFocus();
  }

  Future<void> _addLink() async {
    final selection = _controller.selection;
    if (selection.isCollapsed) return _addPageLink();
    final now =
        _controller.getSelectionStyle().attributes[Attribute.link.key]?.value
            as String?;
    final link = await showDialog<String>(
      context: context,
      builder: (_) => _LinkDialog(now ?? ''),
    );
    if (link == null || !mounted) return;
    _controller.formatSelection(LinkAttribute(link.isEmpty ? null : link));
  }

  void _tick(int offset, bool done) {
    final session = _session!;
    final content = session.content;
    final task = tasksOf(content).where((t) => t.offset == offset).firstOrNull;
    if (task == null) return;
    final ticked = setTicked(task, done: done);
    final kind = ref.read(noteProvider(widget.pageId))?.props.kind;
    session.apply(
      kind == shoppingKind
          ? ticked.compose(sortTicked(content.compose(ticked), offset))
          : ticked,
    );
  }

  /// Opens what can be done with the task at [offset]. The task is followed
  /// while it is open, because the partner may be writing above it.
  Future<void> _openTask(int offset) async {
    final session = _session!;
    final task = tasksOf(session.content)
        .where((t) => offset >= t.offset && offset < t.offset + t.length)
        .firstOrNull;
    if (task == null) return;
    final mark = session.mark(lineAt(session.content, task.offset));
    void setDetails(
      ({int? personId, String? due}) Function(NoteTask task) details,
    ) {
      final offset = mark.line?.offset;
      final task = tasksOf(
        session.content,
      ).where((t) => t.offset == offset).firstOrNull;
      if (task == null) return;
      final (:personId, :due) = details(task);
      session.apply(
        setTaskDetails(session.content, task, personId: personId, due: due),
      );
    }

    FocusScope.of(context).unfocus();
    await showTaskSheet(
      context,
      task,
      TaskActions(
        setPerson: (person) => setDetails(
          (task) => (
            personId: person,
            due: switch (task.due) {
              null => null,
              final due => formatDue(due, hasTime: task.hasTime),
            },
          ),
        ),
        setDue: (due) =>
            setDetails((task) => (personId: task.personId, due: due)),
        move: (by) {
          final content = session.content;
          final lines = linesOf(content);
          final line = mark.line;
          if (line == null) return;
          final index = lines.indexWhere((l) => l.offset == line.offset);
          final target = index + (by > 0 ? by + 1 : by);
          if (target < 0 || target > lines.length) return;
          final to = target == lines.length
              ? lines.last.end
              : lines[target].offset;
          session.apply(moveLine(content, line, to));
          mark.moveTo(to > line.offset ? to - line.length : to);
        },
        delete: () {
          final content = session.content;
          final line = mark.line;
          if (line == null) return;
          final removed = content.slice(line.offset, line.end);
          session.apply(removeLine(content, line));
          var back = line.offset;
          final unfollow = session.follow(
            (change) => back = change.transformPosition(back, force: false),
          );
          showUndo(
            context,
            'Task deleted',
            () => session.applyLater(
              (now) => insertLine(now, removed, _lineStart(now, back)),
            ),
          ).whenComplete(unfollow);
        },
      ),
    );
    mark.release();
  }

  /// Where the line begins that [position] is in now, or the page's end.
  static int _lineStart(Delta content, int position) =>
      position >= lengthOf(content)
      ? position
      : lineAt(content, position).offset;

  // ---- Dragging a task ----

  void _hold(int offset) {
    _letGo();
    final session = _session!;
    _held = session.mark(lineAt(session.content, offset));
    _unfollowDrop = session.follow((change) {
      if (_dropAt.value case final target?) {
        _dropAt.value = change.transformPosition(target, force: false);
      }
    });
  }

  void _letGo() {
    _held?.release();
    _held = null;
    _unfollowDrop?.call();
    _unfollowDrop = null;
    _dropAt.value = null;
  }

  void _dragTo(Offset position) {
    final editor = _editorKey.currentState!.renderEditor;
    final line = lineAt(
      _session!.content,
      editor.getPositionForOffset(position).offset,
    );
    final top = editor
        .getLocalRectForCaret(TextPosition(offset: line.offset))
        .top;
    final bottom = editor
        .getLocalRectForCaret(TextPosition(offset: line.end - 1))
        .bottom;
    final y = editor.globalToLocal(position).dy;
    _dropAt.value = y < (top + bottom) / 2 ? line.offset : line.end;
  }

  void _drop() {
    final target = _dropAt.value, line = _held?.line;
    _letGo();
    final session = _session;
    if (target == null || line == null || session == null) return;
    final content = session.content;
    session.apply(moveLine(content, line, _lineStart(content, target)));
  }

  // ---- Comments and versions ----

  Future<void> _comment(String text) async {
    final session = _session!;
    final selection = _controller.selection;
    final quote = _quote.value;
    final id = await session.sync.comment(
      widget.pageId,
      text,
      quote: quote.characters.take(300).string,
    );
    if (quote.isNotEmpty && selection == _controller.selection) {
      _controller.formatSelection(
        Attribute(NoteComment.attributeFor(id), AttributeScope.inline, true),
      );
      _controller.updateSelection(
        TextSelection.collapsed(offset: selection.end),
        ChangeSource.local,
      );
    }
  }

  void _restore(Delta version) {
    final session = _session!;
    final before = session.content;
    final change = changeBetween(before, version);
    session.apply(change);
    // Only this is undone, not what is written from now on.
    var back = change.invert(before);
    final unfollow = session.follow((c) => back = c.transform(back, true));
    showUndo(
      context,
      'The earlier version is back',
      () => session.applyLater((_) => back),
    ).whenComplete(unfollow);
  }

  Widget _buildPanel(_Panel panel) => switch (panel) {
    _Panel.comments => NoteComments(
      pageId: widget.pageId,
      quote: _quote,
      onComment: _comment,
      openId: _commentId,
    ),
    _Panel.history => NoteHistory(pageId: widget.pageId, onRestore: _restore),
  };

  static String _panelTitle(_Panel panel) =>
      panel == _Panel.comments ? 'Comments' : 'Earlier versions';

  void _showPanel(_Panel panel, {required bool beside, _Panel? shown}) {
    if (beside) {
      setState(() {
        _panelChosen = true;
        _panel = shown == panel ? null : panel;
      });
      return;
    }
    showNoteSheet<void>(
      context,
      (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitle(_panelTitle(panel)),
              Expanded(child: _buildPanel(panel)),
            ],
          ),
        ),
      ),
    );
  }

  // ---- The page as a whole ----

  Future<void> _saveAsTemplate(NotePage page) async {
    await _session?.save();
    final sync = _session?.sync;
    if (sync == null) return;
    await sync.create(asTemplate(_session!.content), {
      'title': page.title,
      'kind': page.props.kind,
      'period': ?page.props.period?.name,
      'is_template': true,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Saved. You both find it under “New page”.'),
        ),
      );
    }
  }

  Future<void> _delete(NotePage page) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete page',
      message:
          '“${page.title}” goes away for both of you. You can bring it '
          'back within 30 days.',
    );
    final sync = _session?.sync;
    if (!confirmed || !mounted || sync == null) return;
    await _session?.save();
    await sync.setProps(page.id, {'deleted': true});
    if (!mounted) return;
    showUndo(
      context,
      'Page deleted',
      () => sync.setProps(page.id, {'deleted': false}),
    );
    widget.onClose?.call();
  }

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(noteProvider(widget.pageId));
    // Words are marked only while their comment is open.
    ref.watch(noteCommentsProvider(widget.pageId));
    final session = _session;
    if (page == null || session == null) {
      final loading = ref.watch(notesLoadedProvider).valueOrNull != true;
      return Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _BackButton(widget.onClose),
          ),
          // On this device already, so it is about to be there.
          if (page != null)
            const SizedBox.shrink()
          else if (loading)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Semantics(
                label: 'Loading',
                child: const SkeletonLines(count: 8),
              ),
            )
          else
            Expanded(
              child: Center(
                child: Text(
                  "This page isn't here anymore.",
                  style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final beside = constraints.maxWidth >= _panelBeside;
        final panel = !beside
            ? null
            : _panelChosen
            ? _panel
            : constraints.maxWidth >= _panelOpen
            ? _Panel.comments
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(page, beside: beside, panel: panel),
            if (page.props.deleted) _buildDeleted(page, session),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: FadeIn(child: _buildText(page, session))),
                  if (panel != null)
                    Container(
                      width: 300,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: NeuColors.surfaceContainerHigh,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SheetTitle(_panelTitle(panel)),
                          Expanded(child: _buildPanel(panel)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            _buildToolbar(session, beside: beside, panel: panel),
          ],
        );
      },
    );
  }

  Widget _buildDeleted(NotePage page, NoteSession session) => Container(
    color: NeuColors.surfaceContainerHigh,
    padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'This page was deleted',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
          ),
        ),
        TextButton(
          onPressed: () => session.sync.setProps(page.id, {'deleted': false}),
          child: const Text('Bring back'),
        ),
      ],
    ),
  );

  Widget _buildTopBar(
    NotePage page, {
    required bool beside,
    required _Panel? panel,
  }) {
    final presence = ref.watch(notePresenceProvider);
    final pair = ref.watch(pairProvider);
    final open = [
      for (final comment in ref.watch(noteCommentsProvider(widget.pageId)))
        if (comment.parentId == null && !comment.resolved) comment,
    ].length;
    final here = presence.page == page.id;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Row(
        children: [
          _BackButton(widget.onClose),
          Expanded(child: _SaveStatus(page)),
          if (here) ...[
            Tooltip(
              message: presence.writingIn == page.id
                  ? '${pair.partnerName} is writing…'
                  : '${pair.partnerName} is here',
              child: PersonAvatar(pair.partner?.id, size: 26),
            ),
            const SizedBox(width: 4),
          ],
          IconButton(
            tooltip: open == 0 ? 'Comments' : 'Comments, $open open',
            isSelected: panel == _Panel.comments,
            icon: Badge(
              isLabelVisible: open > 0,
              label: Text('$open'),
              backgroundColor: NeuColors.tertiary,
              textColor: NeuColors.onTertiary,
              child: const Icon(Icons.chat_bubble_outline),
            ),
            onPressed: () =>
                _showPanel(_Panel.comments, beside: beside, shown: panel),
          ),
          IconButton(
            tooltip: 'Earlier versions',
            isSelected: panel == _Panel.history,
            icon: const Icon(Icons.history),
            onPressed: () =>
                _showPanel(_Panel.history, beside: beside, shown: panel),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'More',
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => showPageSettings(context, page.id),
                child: const Text('Page settings'),
              ),
              if (!page.props.isTemplate)
                PopupMenuItem(
                  value: () => _saveAsTemplate(page),
                  child: const Text('Save as template'),
                ),
              PopupMenuItem(
                value: () => _delete(page),
                child: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildText(NotePage page, NoteSession session) {
    final pair = ref.watch(pairProvider);
    final menu = _menuQuery == null ? null : _matching(_menuQuery!);
    final openComments = _openComments;
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _textWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TitleField(
                key: ValueKey(page.id),
                title: page.props.title,
                onChanged: (title) =>
                    session.sync.setProps(page.id, {'title': title}),
                onDone: _focus.requestFocus,
              ),
              const SizedBox(height: 12),
              _PageFacts(page),
              const SizedBox(height: 12),
              Stack(
                key: _textKey,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: _roomBelow),
                    child: CustomPaint(
                      foregroundPainter: NoteCursorPainter(
                        session: session,
                        editorKey: _editorKey,
                        name: pair.partnerName,
                        color: pair.colorOf(pair.partner?.id),
                        dropAt: _dropAt,
                      ),
                      child: QuillEditor(
                        key: ObjectKey(session),
                        controller: session.controller,
                        focusNode: _focus,
                        scrollController: _scroll,
                        config: QuillEditorConfig(
                          editorKey: _editorKey,
                          scrollable: false,
                          minHeight: 120,
                          placeholder: 'Write, or type / to add something',
                          customStyles: noteStyles(context),
                          customStyleBuilder: (attribute) => noteTextStyle(
                            attribute,
                            openComments: openComments,
                          ),
                          embedBuilders: noteEmbeds(
                            onTask: _openTask,
                            onPage: widget.onOpen,
                          ),
                          customLeadingBlockBuilder: _buildLeading,
                          onKeyPressed: _onKey,
                          onTapOutsideEnabled: false,
                        ),
                      ),
                    ),
                  ),
                  // The empty part below the text belongs to it as well.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: _roomBelow,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTap: () {
                        _controller.updateSelection(
                          TextSelection.collapsed(
                            offset: _controller.document.length - 1,
                          ),
                          ChangeSource.local,
                        );
                        _focus.requestFocus();
                      },
                    ),
                  ),
                  if (menu != null && menu.isNotEmpty)
                    Positioned(
                      left: _menuAt.dx,
                      top: _menuAt.dy,
                      child: NoteCommandMenu(
                        commands: menu,
                        selected: _menuIndex,
                        onChosen: _choose,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _buildLeading(Node line, LeadingConfig config) {
    final kind = config.attribute.value;
    if (kind != 'checked' && kind != 'unchecked') return null;
    return _TaskLeading(
      done: config.value,
      onTick: (done) => _tick(line.documentOffset, done),
      onOptions: () => _openTask(line.documentOffset),
      onDown: () => _hold(line.documentOffset),
      onDrag: _dragTo,
      onDrop: _drop,
      onDragCancel: _letGo,
    );
  }

  Widget _buildToolbar(
    NoteSession session, {
    required bool beside,
    required _Panel? panel,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: NeuColors.surfaceContainerLow,
        border: Border(top: BorderSide(color: NeuColors.surfaceContainerHigh)),
      ),
      child: SafeArea(
        top: false,
        child: TextFieldTapRegion(
          child: ListenableBuilder(
            listenable: session.controller,
            builder: (context, _) {
              final style = session.controller.getSelectionStyle().attributes;
              final list = style[Attribute.list.key]?.value;
              final isTask = list == 'checked' || list == 'unchecked';
              Widget button(
                String tooltip,
                IconData icon,
                VoidCallback? onTap, {
                bool on = false,
              }) => IconButton(
                tooltip: tooltip,
                icon: Icon(icon, size: 22),
                isSelected: on,
                color: on ? NeuColors.primary : NeuColors.onSurfaceVariant,
                                onPressed: onTap,
              );
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    button(
                      'Task',
                      Icons.check_box_outlined,
                      () => _toggle(Attribute.unchecked),
                      on: isTask,
                    ),
                    button(
                      'Person, day and more',
                      Icons.edit_calendar,
                      isTask
                          ? () => _openTask(_controller.selection.start)
                          : null,
                    ),
                    button(
                      'Bold',
                      Icons.format_bold,
                      () => _toggle(Attribute.bold),
                      on: style.containsKey(Attribute.bold.key),
                    ),
                    button(
                      'List',
                      Icons.format_list_bulleted,
                      () => _toggle(Attribute.ul),
                      on: list == 'bullet',
                    ),
                    button('Photo', Icons.photo_outlined, _addPhoto),
                    button(
                      'Undo',
                      Icons.undo,
                      session.controller.hasUndo ? _controller.undo : null,
                    ),
                    button(
                      'Redo',
                      Icons.redo,
                      session.controller.hasRedo ? _controller.redo : null,
                    ),
                    button(
                      'Heading',
                      Icons.title,
                      () => _toggle(Attribute.h2),
                      on: style[Attribute.header.key]?.value == 2,
                    ),
                    button(
                      'Italic',
                      Icons.format_italic,
                      () => _toggle(Attribute.italic),
                      on: style.containsKey(Attribute.italic.key),
                    ),
                    button(
                      'Link',
                      Icons.link,
                      _addLink,
                      on: style.containsKey(Attribute.link.key),
                    ),
                    button(
                      'Comment',
                      Icons.add_comment_outlined,
                      () => panel == _Panel.comments
                          ? null
                          : _showPanel(_Panel.comments, beside: beside),
                      on: _commentId != null,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton(this.onPressed);

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => onPressed == null
      ? const SizedBox(width: 16, height: 48)
      : IconButton(
          tooltip: 'Back to all pages',
          icon: const Icon(Icons.arrow_back),
          onPressed: onPressed,
        );
}

/// Whether the page has reached the server.
class _SaveStatus extends ConsumerWidget {
  const _SaveStatus(this.page);

  final NotePage page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (page.sendError case final error?) {
      return Semantics(
        liveRegion: true,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: NeuColors.error,
            alignment: Alignment.centerLeft,
          ),
          icon: const Icon(Icons.error_outline, size: 18),
          label: Text(
            'Not sent. $error Tap to try again.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onPressed: () => ref.read(notesSyncProvider)?.retry(page.id),
        ),
      );
    }
    final waiting =
        ref.watch(unsentNotesProvider).valueOrNull?.contains(page.id) ?? false;
    final connected = ref.watch(
      chatConnectionProvider.select((c) => c.connected),
    );
    return Text(
      !waiting
          ? 'Saved'
          : connected
          ? 'Saving…'
          : 'Saved on this device',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodyMd.copyWith(
        fontSize: 13,
        color: NeuColors.onSurfaceVariant,
      ),
    );
  }
}

class _TitleField extends StatefulWidget {
  const _TitleField({
    super.key,
    required this.title,
    required this.onChanged,
    required this.onDone,
  });

  final String title;
  final ValueChanged<String> onChanged;
  final VoidCallback onDone;

  @override
  State<_TitleField> createState() => _TitleFieldState();
}

class _TitleFieldState extends State<_TitleField> {
  late final _text = TextEditingController(text: widget.title);
  Timer? _timer;

  @override
  void didUpdateWidget(_TitleField old) {
    super.didUpdateWidget(old);
    // What is being typed here is newer.
    if (widget.title != old.title &&
        _timer == null &&
        widget.title != _text.text) {
      _text.text = widget.title;
    }
  }

  @override
  void dispose() {
    _save();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
    widget.onChanged(_text.text);
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    autofocus: widget.title.isEmpty,
    maxLines: null,
    maxLength: 200,
    textInputAction: TextInputAction.next,
    textCapitalization: TextCapitalization.sentences,
    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
    style: AppTextStyles.headlineLg.copyWith(color: NeuColors.onSurface),
    decoration: InputDecoration(
      hintText: 'Title',
      hintStyle: AppTextStyles.headlineLg.copyWith(color: NeuColors.onSurfaceVariant),
      border: InputBorder.none,
      isCollapsed: true,
      counterText: '',
    ),
    onChanged: (_) {
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 400), _save);
    },
    onEditingComplete: () {
      _save();
      widget.onDone();
    },
  );
}

/// Whose page it is, its label and dates, and how much is done.
class _PageFacts extends ConsumerWidget {
  const _PageFacts(this.page);

  final NotePage page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(pairProvider);
    final props = page.props;
    void open() => showPageSettings(context, page.id);
    final tasks = page.tasks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (props.isTemplate)
              const NoteChip('Template', icon: Icons.copy_all_outlined),
            NoteChip(
              switch (pair.nameOf(props.ownerId)) {
                null => 'Ours',
                'You' => 'Mine',
                final name => name,
              },
              icon: props.ownerId == null
                  ? Icons.people_outline
                  : Icons.person_outline,
              onTap: open,
            ),
            if (props.period case final period?)
              NoteChip(
                period.name[0].toUpperCase() + period.name.substring(1),
                onTap: open,
              ),
            if (props.deadline case final deadline?)
              NoteChip(
                dueLabel(deadline),
                icon: Icons.event_outlined,
                color: daysUntil(deadline) < 0 ? NeuColors.error : null,
                onTap: open,
              ),
            if (props.reminderCadence case final cadence?)
              NoteChip(
                switch (cadence) {
                  ReminderCadence.daily => 'Every day',
                  ReminderCadence.weekly => 'Every week',
                  ReminderCadence.monthly => 'Every month',
                },
                icon: Icons.notifications_outlined,
                onTap: open,
              ),
            if (props.deadline == null)
              NoteChip('Add a deadline', icon: Icons.add, onTap: open),
          ],
        ),
        if (tasks > 0) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: NeuProgressBar(progress: page.doneCount * 100 / tasks),
              ),
              const SizedBox(width: 12),
              Text(
                '${page.doneCount} of $tasks done',
                style: AppTextStyles.bodyMd.copyWith(
                  fontSize: 13,
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A tap or a drag. It takes every touch of the handle at once, because the
/// editor would otherwise select text with the mouse.
class _HandleRecognizer extends OneSequenceGestureRecognizer {
  late VoidCallback onDown;
  late VoidCallback onTap;
  late ValueChanged<Offset> onDrag;
  late VoidCallback onDrop;
  late VoidCallback onDragCancel;

  Offset _start = Offset.zero;
  bool _dragging = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _start = event.position;
    _dragging = false;
    onDown();
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _dragging |=
          (event.position - _start).distance >
          computeHitSlop(event.kind, gestureSettings);
      if (_dragging) onDrag(event.position);
    } else if (event is PointerUpEvent) {
      _dragging ? onDrop() : onTap();
    } else if (event is PointerCancelEvent) {
      onDragCancel();
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'task handle';
}

/// In front of a task: a handle to drag it by or tap for more, and the box.
class _TaskLeading extends StatelessWidget {
  const _TaskLeading({
    required this.done,
    required this.onTick,
    required this.onOptions,
    required this.onDown,
    required this.onDrag,
    required this.onDrop,
    required this.onDragCancel,
  });

  final bool done;
  final ValueChanged<bool> onTick;
  final VoidCallback onOptions;
  final VoidCallback onDown;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onDrop;
  final VoidCallback onDragCancel;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: taskLeadingWidth,
    height: 24,
    child: Row(
      children: [
        Semantics(
          button: true,
          label: 'Person, day and more',
          onTap: onOptions,
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            gestures: {
              _HandleRecognizer:
                  GestureRecognizerFactoryWithHandlers<_HandleRecognizer>(
                    _HandleRecognizer.new,
                    (recognizer) => recognizer
                      ..onDown = onDown
                      ..onTap = onOptions
                      ..onDrag = onDrag
                      ..onDrop = onDrop
                      ..onDragCancel = onDragCancel,
                  ),
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: SizedBox(
                width: 24,
                height: 24,
                child: Icon(
                  Icons.drag_indicator,
                  size: 18,
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        Semantics(
          checked: done,
          label: done ? 'Done' : 'Not done',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTick(!done),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: SizedBox(
                width: 32,
                height: 24,
                child: Icon(
                  done ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 22,
                  color: done ? NeuColors.primary : NeuColors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog(this.link);

  final String link;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _text = TextEditingController(text: widget.link);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final text = _text.text.trim();
    Navigator.pop(
      context,
      text.isEmpty || text.contains(RegExp('^(https?|mailto|tel):'))
          ? text
          : 'https://$text',
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: NeuColors.surfaceContainerHigh,
    title: const Text('Link'),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(hintText: 'example.com'),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      if (widget.link.isNotEmpty)
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Remove'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _done, child: const Text('Save')),
    ],
  );
}
