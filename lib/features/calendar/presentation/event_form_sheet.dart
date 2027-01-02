import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_message.dart';
import '../../../core/services/google_calendar_service.dart';
import '../../../core/services/push_reminders.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_toggle.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/save_button.dart';
import '../../../shared/widgets/try_save.dart';
import '../data/calendar_providers.dart';
import '../data/calendar_repository.dart';
import '../domain/calendar_event.dart';
import 'choice_pills.dart';

/// Adds an event or changes one, and stays open until that is saved.
class EventFormSheet extends ConsumerStatefulWidget {
  const EventFormSheet({
    super.key,
    this.initial,
    required this.anchorDay,
  });

  final CalendarEvent? initial;

  /// The day of a new event.
  final DateTime anchorDay;

  static Future<void> show(
    BuildContext context, {
    CalendarEvent? initial,
    required DateTime anchorDay,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EventFormSheet(initial: initial, anchorDay: anchorDay),
    );
  }

  @override
  ConsumerState<EventFormSheet> createState() => _EventFormSheetState();
}

class _EventFormSheetState extends ConsumerState<EventFormSheet> {
  late final CalendarEvent? _event = widget.initial;
  late final _title = TextEditingController(text: _event?.title)
    ..addListener(() => setState(() {}));
  late final _location = TextEditingController(text: _event?.location);

  late DateTime _start = _event?.startAt.toLocal() ??
      DateTime(widget.anchorDay.year, widget.anchorDay.month,
          widget.anchorDay.day, 9);
  late DateTime? _end = _event == null
      ? _start.add(const Duration(hours: 1))
      : _event.endAt?.toLocal();
  late bool _allDay = _event?.allDay ?? false;
  late bool _isMajor = _event?.isMajor ?? false;
  late ReminderLead _reminder =
      ReminderLead.fromMinutes(_event?.reminderLeadMinutes);
  late EventRepeat? _repeat = _event?.repeat;
  late DateTime? _until = _event?.repeatUntil;

  late String? _googleId = _event?.googleEventId;
  late bool _exported = _event?.isExported ?? false;
  bool _exporting = false;
  String? _exportError;

  bool get _untilTooEarly =>
      _repeat != null && _until != null && _until!.isBefore(dayOf(_start));

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _save() {
    final location = _location.text.trim();
    return ref.read(calendarEventsProvider.notifier).save(
          _event?.id,
          EventDraft(
            title: _title.text.trim(),
            startAt: _allDay ? dayOf(_start) : _start,
            endAt: _allDay ? null : _end,
            allDay: _allDay,
            location: location.isEmpty ? null : location,
            isMajor: _isMajor,
            reminderLeadMinutes:
                _reminder == ReminderLead.none ? null : _reminder.minutes,
            repeat: _repeat,
            repeatUntil: _repeat == null ? null : _until,
          ),
        );
  }

  Future<void> _delete() async {
    final event = _event!;
    final confirmed = await confirmDelete(
      context,
      title: 'Delete event?',
      message: event.repeat == null
          ? '"${event.title}" will be gone for both of you.'
          : '"${event.title}" will be gone for both of you, '
              'every time it repeats.',
    );
    if (!confirmed || !mounted) return;
    final notifier = ref.read(calendarEventsProvider.notifier);
    trySave(context, () => notifier.remove(event.id));
    Navigator.pop(context);
  }

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _exportError = null;
    });
    final notifier = ref.read(calendarEventsProvider.notifier);
    try {
      // Kept, so that trying again doesn't add it to Google twice.
      _googleId ??=
          await ref.read(appLockProvider).errand(() =>
              ref.read(googleCalendarServiceProvider).exportEvent(_event!));
      await notifier.markExported(_event!.id, _googleId!);
      _exported = true;
    } on GoogleExportCancelledException {
      // The user closed Google's own window.
    } catch (error) {
      _exportError = _googleId == null
          ? "Couldn't add it to Google Calendar. Try again."
          : errorMessage(error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Moves the whole event, so that it keeps its length.
  void _moveStart(DateTime start) => setState(() {
        _end = _end?.add(start.difference(_start));
        _start = start;
      });

  Future<DateTime?> _pickDay(DateTime initial, {DateTime? first}) =>
      showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first ?? DateTime(2000),
        lastDate: DateTime(2100),
      );

  Future<void> _pickDate() async {
    final day = await _pickDay(_start);
    if (day == null) return;
    _moveStart(DateTime(
        day.year, day.month, day.day, _start.hour, _start.minute));
  }

  Future<void> _pickUntil() async {
    final first = dayOf(_start);
    final until = _until;
    final day = await _pickDay(
        until == null || until.isBefore(first) ? first : until,
        first: first);
    if (day != null) setState(() => _until = day);
  }

  Future<void> _pickStartTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time == null) return;
    _moveStart(DateTime(
        _start.year, _start.month, _start.day, time.hour, time.minute));
  }

  Future<void> _pickEndTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
          _end ?? _start.add(const Duration(hours: 1))),
    );
    if (time == null) return;
    DateTime onDay(int day) => DateTime(
        _start.year, _start.month, day, time.hour, time.minute);
    final sameDay = onDay(_start.day);
    setState(() =>
        _end = sameDay.isAfter(_start) ? sameDay : onDay(_start.day + 1));
  }

  @override
  Widget build(BuildContext context) {
    final editing = _event != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scroll) => Material(
          color: NeuColors.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _heading(editing ? 'Edit event' : 'New event'),
                  const SizedBox(height: 16),
                  _textField(_title, 'What is it?', autofocus: !editing),
                  const SizedBox(height: 16),
                  _when(),
                  const SizedBox(height: 24),
                  _label('Repeats'),
                  ..._repeats(),
                  const SizedBox(height: 24),
                  _textField(_location, 'Where? (optional)'),
                  const SizedBox(height: 16),
                  NeuCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 4),
                    child: _toggle('Major event', _isMajor,
                        (value) => setState(() => _isMajor = value)),
                  ),
                  if (ref.watch(remindersAvailableProvider)) ...[
                    const SizedBox(height: 24),
                    _label('Reminder'),
                    ChoicePills(
                      options: const {
                        ReminderLead.none: 'None',
                        ReminderLead.halfHour: '30 minutes before',
                        ReminderLead.oneHour: '1 hour before',
                        ReminderLead.oneDay: '1 day before',
                        ReminderLead.oneWeek: '1 week before',
                      },
                      selected: _reminder,
                      onChanged: (lead) => setState(() => _reminder = lead),
                    ),
                  ],
                  if (editing) ..._google(),
                  const SizedBox(height: 32),
                  if (_event?.repeat != null) ...[
                    _note('Changes apply every time it repeats.'),
                    const SizedBox(height: 12),
                  ],
                  SaveButton(
                    label: editing ? 'Save' : 'Add event',
                    onSave: _title.text.trim().isEmpty || _untilTooEarly
                        ? null
                        : _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(String title) => Row(
        children: [
          NeuButton(
            label: 'Close',
            onTap: () => Navigator.pop(context),
            child: Icon(Icons.close, color: NeuColors.onSurface),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineMd
                    .copyWith(color: NeuColors.onSurface),
              ),
            ),
          ),
          if (_event == null)
            const SizedBox(width: 48)
          else
            NeuButton(
              label: 'Delete event',
              onTap: _delete,
              child: Icon(Icons.delete_outline, color: NeuColors.error),
            ),
        ],
      );

  Widget _when() => NeuCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            _toggle('All day', _allDay,
                (value) => setState(() => _allDay = value)),
            _row(_repeat == null ? 'Day' : 'First day', formatShortDate(_start),
                _pickDate),
            Reveal(
              open: !_allDay,
              child: Column(
                children: [
                  _row('Starts', formatTime(_start), _pickStartTime),
                  _row(
                      'Ends',
                      switch (_end) {
                        null => 'Add a time',
                        final end when sameDay(end, _start) => formatTime(end),
                        final end => '${formatTime(end)}, next day',
                      },
                      _pickEndTime),
                ],
              ),
            ),
          ],
        ),
      );

  List<Widget> _repeats() => [
        ChoicePills<EventRepeat?>(
          options: {
            null: 'Never',
            for (final repeat in EventRepeat.values) repeat: repeat.label,
          },
          selected: _repeat,
          onChanged: (repeat) => setState(() => _repeat = repeat),
        ),
        Reveal(
          open: _repeat != null,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: NeuCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: _row(
                        'Until',
                        _until == null ? 'No end' : formatShortDate(_until!),
                        _pickUntil),
                  ),
                  if (_until != null)
                    IconButton(
                      tooltip: 'Remove the end',
                      onPressed: () => setState(() => _until = null),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (_untilTooEarly) ...[
          const SizedBox(height: 8),
          _note("It can't end before its first day.", color: NeuColors.error),
        ],
      ];

  List<Widget> _google() {
    if (_exported) {
      return [
        const SizedBox(height: 24),
        _note('This event is in Google Calendar.'),
      ];
    }
    if (!ref.watch(googleCalendarServiceProvider).available) return const [];
    return [
      const SizedBox(height: 16),
      TextButton.icon(
        onPressed: _exporting ? null : _export,
        icon: const Icon(Icons.calendar_month_outlined, size: 20),
        label: Text(_exporting ? 'Adding…' : 'Add to Google Calendar'),
      ),
      if (_exportError case final error?) _note(error, color: NeuColors.error),
    ];
  }

  Widget _textField(TextEditingController controller, String label,
          {bool autofocus = false}) =>
      NeuCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: label,
            border: InputBorder.none,
            labelStyle: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant),
          ),
          style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style:
              AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        ),
      );

  Widget _note(String text, {Color? color}) => Semantics(
        liveRegion: color == NeuColors.error,
        child: Text(text,
            style: AppTextStyles.bodyMd
                .copyWith(color: color ?? NeuColors.onSurfaceVariant)),
      );

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) =>
      Row(
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Text(label,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurface)),
            ),
          ),
          NeuToggle(value: value, onChanged: onChanged, label: label),
        ],
      );

  Widget _row(String label, String value, VoidCallback onTap) => Pressable(
        onTap: onTap,
        child: Row(
          children: [
            Text(
              label,
              style: AppTextStyles.bodyMd
                  .copyWith(color: NeuColors.onSurfaceVariant),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style:
                    AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
              ),
            ),
          ],
        ),
      );
}
