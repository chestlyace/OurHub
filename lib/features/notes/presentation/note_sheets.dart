import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../data/notes_providers.dart';
import '../domain/note_page.dart';
import '../domain/note_templates.dart';
import 'note_format.dart';

/// Lets the user choose what to start with, makes the page and returns its ID.
Future<String?> showNewPage(BuildContext context) =>
    showNoteSheet(context, (_) => const _NewPageSheet());

class _NewPageSheet extends ConsumerWidget {
  const _NewPageSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = [
      for (final page in ref.watch(allNotesProvider).valueOrNull ?? const <NotePage>[])
        if (page.props.isTemplate && !page.props.deleted) page,
    ];
    final pair = ref.watch(pairProvider);

    Future<void> create(Delta content, Json props) async {
      final id = await ref.read(notesSyncProvider)?.create(content, props);
      if (context.mounted) Navigator.pop(context, id);
    }

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const SheetTitle('New page'),
        for (final template in noteTemplates)
          _TemplateTile(
            icon: noteIcon(template.kind),
            name: template.name,
            description: template.description,
            onTap: () => create(
              template.content(
                  me: pair.me?.name ?? 'Me', partner: pair.partnerName),
              {'kind': template.kind, ...template.props},
            ),
          ),
        if (own.isNotEmpty) const SheetLabel('Your templates'),
        for (final page in own)
          _TemplateTile(
            icon: noteIcon(page.props.kind),
            name: page.title,
            description: 'Made by the two of you',
            onTap: () => create(page.content, {
              'title': page.props.title,
              'kind': page.props.kind,
              'period': ?page.props.period?.name,
            }),
            menu: PopupMenuButton<VoidCallback>(
              tooltip: 'Template options',
              iconColor: NeuColors.onSurfaceVariant,
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => Navigator.pop(context, page.id),
                  child: const Text('Change the template'),
                ),
                PopupMenuItem(
                  value: () async {
                    if (await confirmDelete(context,
                        title: 'Delete template',
                        message:
                            'Pages made from “${page.title}” stay as they are.')) {
                      await ref
                          .read(notesSyncProvider)
                          ?.setProps(page.id, {'deleted': true});
                    }
                  },
                  child: const Text('Delete'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TemplateTile extends StatelessWidget {
  const _TemplateTile(
      {required this.icon,
      required this.name,
      required this.description,
      required this.onTap,
      this.menu});

  final IconData icon;
  final String name;
  final String description;
  final VoidCallback onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, color: NeuColors.primary),
        title: Text(name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface)),
        subtitle: Text(description,
            style: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant)),
        trailing: menu,
        onTap: onTap,
      );
}

Future<DateTime?> _pickDay(BuildContext context, DateTime? current) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current ?? now,
    firstDate: DateTime(now.year - 5),
    lastDate: DateTime(now.year + 20),
  );
}

/// Whom a page belongs to, its label, deadline and reminder. Everything is
/// saved as it is chosen.
Future<void> showPageSettings(BuildContext context, String pageId) =>
    showNoteSheet(context, (_) => _PageSettingsSheet(pageId));

class _PageSettingsSheet extends ConsumerWidget {
  const _PageSettingsSheet(this.pageId);

  final String pageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final props = ref.watch(noteProvider(pageId))?.props;
    if (props == null) return const SizedBox.shrink();
    final pair = ref.watch(pairProvider);
    void set(Json values) =>
        ref.read(notesSyncProvider)?.setProps(pageId, values);

    final deadline = props.deadline;
    final time =
        TimeOfDay(hour: props.reminderHour, minute: props.reminderMinute);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const SheetTitle('Page settings'),
        Text('You can both read and change every page.',
            style: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant)),
        const SheetLabel('Belongs to'),
        NoteChoice<int?>(
          choices: {
            null: 'Both of us',
            if (pair.me case final me?) me.id: 'Me',
            if (pair.partner case final partner?) partner.id: partner.name,
          },
          value: props.ownerId,
          onChanged: (owner) => set({'owner_id': owner}),
        ),
        const SheetLabel('Label'),
        NoteChoice<NotePeriod?>(
          choices: const {
            null: 'None',
            NotePeriod.weekly: 'Weekly',
            NotePeriod.monthly: 'Monthly',
            NotePeriod.yearly: 'Yearly',
          },
          value: props.period,
          onChanged: (period) => set({'period': period?.name}),
        ),
        const SheetLabel('Deadline'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            NoteChip(
              deadline == null ? 'Choose a day' : dueLabel(deadline),
              icon: Icons.event_outlined,
              onTap: () async {
                final day = await _pickDay(context, deadline);
                if (day != null) {
                  set({'deadline': formatDue(day, hasTime: false)});
                }
              },
            ),
            if (deadline != null)
              NoteChip('Remove',
                  icon: Icons.close, onTap: () => set({'deadline': null})),
          ],
        ),
        const SheetLabel('Reminder'),
        NoteChoice<ReminderCadence?>(
          choices: const {
            null: 'Off',
            ReminderCadence.daily: 'Every day',
            ReminderCadence.weekly: 'Every week',
            ReminderCadence.monthly: 'Every month',
          },
          value: props.reminderCadence,
          onChanged: (cadence) => set({
            'reminder_cadence': cadence?.name,
            'reminder_hour': props.reminderHour,
            'reminder_minute': props.reminderMinute,
          }),
        ),
        if (props.reminderCadence != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: NoteChip(
                'At ${time.format(context)}',
                icon: Icons.schedule,
                onTap: () async {
                  final chosen =
                      await showTimePicker(context: context, initialTime: time);
                  if (chosen != null) {
                    set({
                      'reminder_hour': chosen.hour,
                      'reminder_minute': chosen.minute,
                    });
                  }
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// What the user can do with a task, besides writing in it.
class TaskActions {
  const TaskActions({
    required this.setPerson,
    required this.setDue,
    required this.move,
    required this.delete,
  });

  final ValueChanged<int?> setPerson;
  final ValueChanged<String?> setDue;

  /// Moves it by one line, up or down.
  final void Function(int by) move;
  final VoidCallback delete;
}

Future<void> showTaskSheet(
        BuildContext context, NoteTask task, TaskActions actions) =>
    showNoteSheet(context, (_) => _TaskSheet(task, actions));

class _TaskSheet extends ConsumerStatefulWidget {
  const _TaskSheet(this.task, this.actions);

  final NoteTask task;
  final TaskActions actions;

  @override
  ConsumerState<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends ConsumerState<_TaskSheet> {
  late int? _person = widget.task.personId;
  late DateTime? _due = widget.task.due;
  late bool _hasTime = widget.task.hasTime;

  void _setDue(VoidCallback change) {
    setState(change);
    widget.actions.setDue(
        _due == null ? null : formatDue(_due!, hasTime: _hasTime));
  }

  void _setDay(DateTime day) => _setDue(() => _due = DateTime(day.year, day.month,
      day.day, _hasTime ? _due!.hour : 0, _hasTime ? _due!.minute : 0));

  @override
  Widget build(BuildContext context) {
    final pair = ref.watch(pairProvider);
    final due = _due;
    final today = DateTime.now();
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        SheetTitle(widget.task.text.isEmpty ? 'Task' : widget.task.text),
        const SheetLabel('For'),
        NoteChoice<int?>(
          choices: {
            null: 'Both of us',
            if (pair.me case final me?) me.id: 'Me',
            if (pair.partner case final partner?) partner.id: partner.name,
          },
          value: _person,
          onChanged: (person) {
            setState(() => _person = person);
            widget.actions.setPerson(person);
          },
        ),
        const SheetLabel('Due'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (due == null) ...[
              NoteChip('Today', onTap: () => _setDay(today)),
              NoteChip('Tomorrow', onTap: () => _setDay(tomorrow)),
            ],
            NoteChip(
              due == null ? 'Choose a day' : dueLabel(due),
              icon: Icons.event_outlined,
              onTap: () async {
                final day = await _pickDay(context, due);
                if (day != null && mounted) _setDay(day);
              },
            ),
            if (due != null) ...[
              NoteChip(
                _hasTime
                    ? 'Remind at ${TimeOfDay.fromDateTime(due).format(context)}'
                    : 'Remind at a time',
                icon: Icons.notifications_outlined,
                onTap: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: _hasTime
                        ? TimeOfDay.fromDateTime(due)
                        : const TimeOfDay(hour: 9, minute: 0),
                  );
                  if (time == null || !mounted) return;
                  _setDue(() {
                    _due = DateTime(due.year, due.month, due.day, time.hour,
                        time.minute);
                    _hasTime = true;
                  });
                },
              ),
              NoteChip('Remove', icon: Icons.close, onTap: () {
                _setDue(() {
                  _due = null;
                  _hasTime = false;
                });
              }),
            ],
          ],
        ),
        const SheetLabel('Task'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            NoteChip('Move up',
                icon: Icons.arrow_upward, onTap: () => widget.actions.move(-1)),
            NoteChip('Move down',
                icon: Icons.arrow_downward,
                onTap: () => widget.actions.move(1)),
            NoteChip('Delete', icon: Icons.delete_outline, color: NeuColors.error,
                onTap: () {
              Navigator.pop(context);
              widget.actions.delete();
            }),
          ],
        ),
      ],
    );
  }
}

/// Lets the user choose another page to link to.
Future<NotePage?> showPagePicker(BuildContext context, {String? except}) =>
    showNoteSheet(context, (_) => _PagePicker(except));

class _PagePicker extends ConsumerStatefulWidget {
  const _PagePicker(this.except);

  final String? except;

  @override
  ConsumerState<_PagePicker> createState() => _PagePickerState();
}

class _PagePickerState extends ConsumerState<_PagePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final pages = [
      for (final page in ref.watch(allNotesProvider).valueOrNull ?? const <NotePage>[])
        if (!page.props.deleted &&
            !page.props.isTemplate &&
            page.id != widget.except &&
            page.title.toLowerCase().contains(_query))
          page,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const SheetTitle('Link to a page'),
        TextField(
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'Find a page', prefixIcon: Icon(Icons.search)),
          onChanged: (text) =>
              setState(() => _query = text.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        if (pages.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('No page found',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMd
                    .copyWith(color: NeuColors.onSurfaceVariant)),
          ),
        for (final page in pages)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(noteIcon(page.props.kind),
                color: NeuColors.onSurfaceVariant),
            title: Text(page.title,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => Navigator.pop(context, page),
          ),
      ],
    );
  }
}
