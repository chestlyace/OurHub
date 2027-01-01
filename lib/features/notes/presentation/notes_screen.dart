import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app.dart' show homeTabProvider;
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/glass_nav_bar.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_progress_bar.dart';
import '../../../shared/widgets/neu_well.dart';
import '../data/notes_providers.dart';
import '../domain/note_edits.dart';
import '../domain/note_page.dart';
import 'note_editor.dart';
import 'note_format.dart';
import 'note_sheets.dart';

/// The page beside the list, where there is room for both.
final openNoteProvider = StateProvider<String?>((ref) => null);

/// From this width on, the list and a page are side by side.
const _twoPanes = 720.0;

/// The second tab: every page the two share.
class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        backgroundColor: NeuColors.background,
        // The home screen makes room for the keyboard only where it is needed.
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(builder: (context, constraints) {
            if (constraints.maxWidth < _twoPanes) {
              return _NoteList(
                onOpen: (id) => context.push('/notes/page?id=$id'),
              );
            }
            void open(String? id) =>
                ref.read(openNoteProvider.notifier).state = id;
            final pageId = ref.watch(openNoteProvider);
            return Row(
              children: [
                SizedBox(
                  width: constraints.maxWidth >= 1000 ? 340 : 300,
                  child: _NoteList(onOpen: open, openId: pageId),
                ),
                const VerticalDivider(
                    width: 1, color: NeuColors.surfaceContainerHigh),
                Expanded(
                  child: pageId == null
                      ? Center(
                          child: Text('Choose a page, or make a new one.',
                              style: AppTextStyles.bodyMd.copyWith(
                                  color: NeuColors.onSurfaceVariant)),
                        )
                      : NoteEditor(
                          key: ValueKey(pageId),
                          pageId: pageId,
                          onOpen: open,
                          onClose: () => open(null),
                        ),
                ),
              ],
            );
          }),
        ),
      );
}

/// A page on a screen of its own.
class NotePageScreen extends ConsumerWidget {
  const NotePageScreen({super.key, required this.pageId});

  final String pageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        backgroundColor: NeuColors.background,
        body: SafeArea(
          bottom: false,
          child: NoteEditor(
            key: ValueKey(pageId),
            pageId: pageId,
            onOpen: (id) => context.push('/notes/page?id=$id'),
            onClose: () {
              if (context.canPop()) return context.pop();
              // Opened from its address.
              ref.read(homeTabProvider.notifier).state = 1;
              context.go('/home');
            },
          ),
        ),
      );
}

enum _Whose { all, mine, partner, ours }

class _NoteList extends ConsumerStatefulWidget {
  const _NoteList({required this.onOpen, this.openId});

  final ValueChanged<String> onOpen;
  final String? openId;

  @override
  ConsumerState<_NoteList> createState() => _NoteListState();
}

class _NoteListState extends ConsumerState<_NoteList> {
  static const _dueDays = 7;
  static const _dueShown = 3;

  final _search = TextEditingController();
  _Whose _whose = _Whose.all;
  NotePeriod? _period;
  bool _allDue = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final id = await showNewPage(context);
    if (id != null && mounted) widget.onOpen(id);
  }

  Future<void> _tick(NotePage page, NoteTask task, {required bool done}) async {
    await ref.read(notesSyncProvider)?.edit(page.id, rebase: (now) {
      // The page may have changed since the list was drawn.
      final same = tasksOf(now.content)
          .where((t) => t.text == task.text && t.done != done)
          .toList()
        ..sort((a, b) => (a.offset - task.offset)
            .abs()
            .compareTo((b.offset - task.offset).abs()));
      return same.isEmpty ? Delta() : setTicked(same.first, done: done);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the live connection to the notes.
    ref.watch(notePresenceProvider.select((_) => null));
    final pair = ref.watch(pairProvider);
    final all = ref.watch(allNotesProvider).valueOrNull;
    final loaded = ref.watch(notesLoadedProvider).valueOrNull ?? false;
    final kept = [
      for (final page in all ?? const <NotePage>[])
        if (!page.props.deleted && !page.props.isTemplate) page,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final deleted = ref.watch(_deletedProvider);
    final periods = {for (final page in kept) ?page.props.period};
    final period = periods.contains(_period) ? _period : null;
    final words = _search.text.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((word) => word.isEmpty);

    final ofPerson = [
      for (final page in kept)
        if (switch (_whose) {
          _Whose.all => true,
          _Whose.mine => page.props.ownerId == pair.me?.id,
          _Whose.partner => page.props.ownerId == pair.partner?.id,
          _Whose.ours => page.props.ownerId == null,
        })
          page,
    ];
    final pages = [
      for (final page in ofPerson)
        if ((period == null || page.props.period == period) &&
            words.every('${page.title}\n${page.text}'.toLowerCase().contains))
          page,
    ];
    final due = [
      if (words.isEmpty)
        for (final page in ofPerson)
          for (final task in page.tasks)
            if (!task.done &&
                task.due != null &&
                daysUntil(task.due!) <= _dueDays)
              (page, task),
    ]..sort((a, b) => a.$2.due!.compareTo(b.$2.due!));

    final bottom = MediaQuery.sizeOf(context).width < wideWindow
        ? GlassNavBar.height + MediaQuery.paddingOf(context).bottom + 16
        : 24.0;
    return Stack(
      children: [
        ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 72),
          children: [
            Semantics(
              header: true,
              child: Text('OurNotes',
                  style: AppTextStyles.display
                      .copyWith(color: NeuColors.onSurface)),
            ),
            const SizedBox(height: 16),
            _buildSearch(),
            const SizedBox(height: 12),
            NoteChoice<_Whose>(
              choices: {
                _Whose.all: 'All',
                _Whose.mine: 'Mine',
                if (pair.partner case final partner?)
                  _Whose.partner: '${partner.name}’s',
                _Whose.ours: 'Ours',
              },
              value: _whose,
              onChanged: (whose) => setState(() => _whose = whose),
            ),
            if (periods.isNotEmpty) ...[
              const SizedBox(height: 8),
              NoteChoice<NotePeriod?>(
                choices: {
                  for (final period in NotePeriod.values)
                    if (periods.contains(period))
                      period: period.name[0].toUpperCase() +
                          period.name.substring(1),
                },
                value: period,
                onChanged: (chosen) => setState(
                    () => _period = chosen == period ? null : chosen),
              ),
            ],
            const SizedBox(height: 20),
            if (due.isNotEmpty) ...[
              _buildDue(due),
              const SizedBox(height: 20),
            ],
            if (pages.isEmpty)
              _buildEmpty(
                  loading: !loaded && kept.isEmpty,
                  filtered: kept.isNotEmpty)
            else
              for (final page in pages)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _NoteCard(
                    page,
                    words: words,
                    selected: page.id == widget.openId,
                    onTap: () => widget.onOpen(page.id),
                  ),
                ),
            if (deleted.isNotEmpty && words.isEmpty)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Recently deleted'),
                onPressed: () =>
                    showNoteSheet<void>(context, (_) => const _DeletedSheet()),
              ),
          ],
        ),
        Positioned(
          right: 20,
          bottom: bottom,
          child: Semantics(
            button: true,
            label: 'New page',
            child: NeuButton(
              onTap: _create,
              size: 56,
              color: NeuColors.primary,
              child: const Icon(Icons.add,
                  color: NeuColors.onPrimary, size: 28),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearch() => NeuWell(
        borderRadius: 9999,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
          decoration: InputDecoration(
            hintText: 'Search in all pages',
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            prefixIcon:
                const Icon(Icons.search, color: NeuColors.onSurfaceVariant),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear the search',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(_search.clear),
                  ),
          ),
        ),
      );

  Widget _buildDue(List<(NotePage, NoteTask)> due) {
    final shown = _allDue ? due : due.take(_dueShown).toList();
    return NeuCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('DUE SOON',
              style:
                  AppTextStyles.labelCaps.copyWith(color: NeuColors.primary)),
          for (final (page, task) in shown)
            InkWell(
              onTap: () => widget.onOpen(page.id),
              child: Row(
                children: [
                  Semantics(
                    label: 'Done: ${task.text}',
                    child: Checkbox(
                      value: false,
                      onChanged: (_) {
                        _tick(page, task, done: true);
                        showUndo(context, 'Done: ${task.text}',
                            () => _tick(page, task, done: false));
                      },
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(task.text.isEmpty ? 'Task' : task.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMd
                                .copyWith(color: NeuColors.onSurface)),
                        Text(page.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMd.copyWith(
                                fontSize: 12,
                                color: NeuColors.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dueLabel(task.due!, hasTime: task.hasTime),
                    style: AppTextStyles.bodyMd.copyWith(
                      fontSize: 12,
                      color: daysUntil(task.due!) < 0
                          ? NeuColors.error
                          : NeuColors.tertiary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  PersonAvatar(task.personId, size: 20),
                ],
              ),
            ),
          if (due.length > _dueShown)
            TextButton(
              onPressed: () => setState(() => _allDue = !_allDue),
              child: Text(_allDue
                  ? 'Show less'
                  : 'Show ${due.length - _dueShown} more'),
            ),
        ],
      ),
    );
  }

  Widget _buildEmpty({required bool loading, required bool filtered}) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(
            child: CircularProgressIndicator(color: NeuColors.primary)),
      );
    }
    return NeuWell(
      borderRadius: 32,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(Icons.edit_note,
              size: 40,
              color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          Text(
            filtered
                ? 'No page matches.'
                : 'Nothing here yet.\nMake a goal, a list or a plan that you both write in.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _NoteCard extends ConsumerWidget {
  const _NoteCard(this.page,
      {required this.words, required this.selected, required this.onTap});

  final NotePage page;
  final List<String> words;
  final bool selected;
  final VoidCallback onTap;

  /// The line that was searched for, or the first one.
  String get _snippet {
    final lines =
        page.text.split('\n').where((line) => line.trim().isNotEmpty);
    return lines
            .where((line) => words.any(line.toLowerCase().contains))
            .firstOrNull ??
        lines.firstOrNull ??
        '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(pairProvider);
    final presence = ref.watch(notePresenceProvider);
    final unsent =
        ref.watch(unsentNotesProvider).valueOrNull?.contains(page.id) ?? false;
    final writing = presence.writingIn == page.id;
    final here = presence.page == page.id;
    final props = page.props;
    final snippet = _snippet;
    final small = AppTextStyles.bodyMd
        .copyWith(fontSize: 12, color: NeuColors.onSurfaceVariant);
    return Semantics(
      button: true,
      selected: selected,
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        color: selected ? NeuColors.surfaceContainerHigh : null,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(noteIcon(props.kind), size: 20, color: NeuColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(page.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.headlineSm
                          .copyWith(color: NeuColors.onSurface)),
                ),
                if (here || writing) ...[
                  const SizedBox(width: 8),
                  PersonAvatar(pair.partner?.id, size: 22),
                ],
              ],
            ),
            if (snippet.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(snippet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant)),
            ],
            if (page.tasks.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NeuProgressBar(
                        progress: page.doneCount * 100 / page.tasks.length),
                  ),
                  const SizedBox(width: 10),
                  Text('${page.doneCount} of ${page.tasks.length}',
                      style: small),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    writing
                        ? '${pair.partnerName} is writing…'
                        : [
                            if (props.period case final period?)
                              period.name[0].toUpperCase() +
                                  period.name.substring(1),
                            [
                              ?pair.nameOf(page.updatedBy),
                              changedLabel(page.updatedAt),
                            ].join(', '),
                          ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: writing
                        ? small.copyWith(color: NeuColors.primary)
                        : small,
                  ),
                ),
                if (props.deadline case final deadline?) ...[
                  const SizedBox(width: 8),
                  Text(
                    'Due ${dueLabel(deadline)}',
                    style: small.copyWith(
                        color: daysUntil(deadline) < 0
                            ? NeuColors.error
                            : NeuColors.tertiary),
                  ),
                ],
                if (unsent || page.sendError != null) ...[
                  const SizedBox(width: 8),
                  Icon(
                    page.sendError == null
                        ? Icons.schedule
                        : Icons.error_outline,
                    size: 14,
                    color: page.sendError == null
                        ? NeuColors.onSurfaceVariant
                        : NeuColors.error,
                    semanticLabel:
                        page.sendError == null ? 'Not sent yet' : 'Not sent',
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Those that the server still has.
final _deletedProvider = Provider<List<NotePage>>((ref) {
  final since = DateTime.now().subtract(const Duration(days: 30));
  return [
    for (final page in ref.watch(allNotesProvider).valueOrNull ?? const <NotePage>[])
      if (page.props.deleted && page.updatedAt.isAfter(since)) page,
  ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
});

class _DeletedSheet extends ConsumerWidget {
  const _DeletedSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deleted = ref.watch(_deletedProvider);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const SheetTitle('Recently deleted'),
        Text(
          deleted.isEmpty
              ? 'Nothing here.'
              : 'Pages are gone for good 30 days after they were deleted.',
          style:
              AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final page in deleted)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(noteIcon(page.props.kind),
                color: NeuColors.onSurfaceVariant),
            title: Text(page.title,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(changedLabel(page.updatedAt)),
            trailing: TextButton(
              onPressed: () => ref
                  .read(notesSyncProvider)
                  ?.setProps(page.id, {'deleted': false}),
              child: const Text('Bring back'),
            ),
          ),
      ],
    );
  }
}
