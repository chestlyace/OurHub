import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/push_reminders.dart';
import '../../../core/services/google_calendar_service.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_well.dart';
import '../data/calendar_providers.dart';
import '../data/calendar_repository.dart';
import '../domain/calendar_event.dart';

/// Bottom sheet for creating or editing a calendar event. Returns a fully
/// built [CalendarEvent] (with id 0 when new) on save, or null when cancelled.
class EventFormSheet extends ConsumerStatefulWidget {
  const EventFormSheet({
    super.key,
    this.initial,
    required this.anchorDay,
  });

  final CalendarEvent? initial;
  final DateTime anchorDay;

  /// Shows the sheet and resolves to the saved event, or null.
  static Future<CalendarEvent?> show(
    BuildContext context, {
    CalendarEvent? initial,
    required DateTime anchorDay,
  }) {
    return showModalBottomSheet<CalendarEvent?>(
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
  late final TextEditingController _titleController;
  late final TextEditingController _locationController;

  late DateTime _start;
  DateTime? _end;
  late bool _allDay;
  late bool _isMajor;
  late ReminderLead _reminder;
  bool _saving = false;
  bool _exporting = false;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    final anchor = widget.anchorDay;
    _titleController = TextEditingController(text: e?.title ?? '');
    _locationController = TextEditingController(text: e?.location ?? '');
    _start = e?.startAt.toLocal() ??
        DateTime(anchor.year, anchor.month, anchor.day, 9);
    _end = e == null
        ? _start.add(const Duration(hours: 1))
        : e.endAt?.toLocal();
    _allDay = e?.allDay ?? false;
    _isMajor = e?.isMajor ?? false;
    _reminder = ReminderLead.fromMinutes(e?.reminderLeadMinutes);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  CalendarEvent _buildEvent() {
    final e = widget.initial;
    return CalendarEvent(
      id: e?.id ?? 0,
      coupleId: e?.coupleId ?? 0,
      createdBy: e?.createdBy ?? 0,
      title: _titleController.text.trim(),
      startAt: _allDay ? DateTime(_start.year, _start.month, _start.day) : _start,
      endAt: _allDay ? null : _end,
      allDay: _allDay,
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      isMajor: _isMajor,
      reminderLeadMinutes: _reminder == ReminderLead.none ? null : _reminder.minutes,
      googleEventId: e?.googleEventId,
    );
  }

  String get _endLabel => switch (_end) {
        null => 'Add end time',
        final end when DateUtils.isSameDay(end, _start) =>
          '${_timeLabel(end)} (end)',
        final end => '${_timeLabel(end)} (end, next day)',
      };

  /// Moves the whole event, so that it keeps its length.
  void _moveStart(DateTime start) {
    setState(() {
      _end = _end?.add(start.difference(_start));
      _start = start;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    _moveStart(DateTime(picked.year, picked.month, picked.day, _start.hour,
        _start.minute));
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (picked == null) return;
    _moveStart(DateTime(_start.year, _start.month, _start.day, picked.hour,
        picked.minute));
  }

  void _addEnd() =>
      setState(() => _end = _start.add(const Duration(hours: 1)));

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_end!),
    );
    if (picked == null) return;
    DateTime onDay(int day) => DateTime(
        _start.year, _start.month, day, picked.hour, picked.minute);
    final sameDay = onDay(_start.day);
    setState(() =>
        _end = sameDay.isAfter(_start) ? sameDay : onDay(_start.day + 1));
  }

  Future<void> _delete() async {
    final e = widget.initial;
    if (e == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NeuColors.surfaceContainer,
        title: Text(
          'Delete event?',
          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        ),
        content: Text(
          e.title,
          style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(calendarRepositoryProvider).deleteEvent(e.id);
      ref.read(calendarEventsProvider.notifier).remove(e.id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: NeuColors.errorContainer,
            content: Text(
              'Could not delete. Try again.',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onErrorContainer),
            ),
          ),
        );
      }
    }
  }

  Future<void> _exportToGoogle() async {
    final e = widget.initial;
    if (e == null || e.isExported || _exporting) return;
    setState(() => _exporting = true);
    try {
      final service = ref.read(googleCalendarServiceProvider);
      final googleId = await service.exportEvent(e);
      final updated =
          await ref.read(calendarRepositoryProvider).markGoogleExported(e.id, googleId);
      ref.read(calendarEventsProvider.notifier).upsert(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: NeuColors.primaryContainer,
            content: Text(
              'Exported to Google Calendar',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onPrimaryContainer),
            ),
          ),
        );
      }
    } on GoogleExportCancelledException {
      // User dismissed the account picker; nothing to do.
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: NeuColors.errorContainer,
            content: Text(
              'Export failed. Try again.',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onErrorContainer),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.initial;
    final title = _isEditing ? 'Edit Event' : 'New Event';

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scroll) => Container(
        decoration: BoxDecoration(
          color: NeuColors.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: NeuColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: neuInverted(radius: 12),
                        child: const Icon(Icons.close, color: NeuColors.onSurface, size: 20),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      title,
                      style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
                    ),
                    const Spacer(),
                    if (_isEditing)
                      GestureDetector(
                        onTap: _delete,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            Icons.delete_outline,
                            color: NeuColors.error,
                            size: 22,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 40),
                  ],
                ),
                const SizedBox(height: 24),
                _sectionLabel('TITLE'),
                NeuCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: TextField(
                    controller: _titleController,
                    autofocus: !_isEditing,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Event name',
                      border: InputBorder.none,
                      hintStyle: AppTextStyles.bodyMd.copyWith(
                        color: NeuColors.onSurfaceVariant,
                      ),
                    ),
                    style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
                  ),
                ),
                const SizedBox(height: 24),
                _sectionLabel('WHEN'),
                NeuCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    children: [
                      _buildRow(
                        Icons.calendar_today_outlined,
                        _dateLabel(_start),
                        onTap: _pickDate,
                      ),
                      if (!_allDay) ...[
                        const Divider(height: 16, color: NeuColors.outlineVariant),
                        _buildRow(
                          Icons.schedule_outlined,
                          _timeLabel(_start),
                          onTap: _pickStartTime,
                        ),
                        const Divider(height: 16, color: NeuColors.outlineVariant),
                        _buildRow(
                          Icons.schedule_outlined,
                          _endLabel,
                          onTap: _end == null ? _addEnd : _pickEndTime,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _allDay = !_allDay),
                        child: NeuWell(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _allDay ? Icons.check_box : Icons.check_box_outline_blank,
                                color: _allDay
                                    ? NeuColors.primary
                                    : NeuColors.onSurfaceVariant,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'All day',
                                style: AppTextStyles.bodyMd.copyWith(
                                  color: _allDay
                                      ? NeuColors.onSurface
                                      : NeuColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _isMajor = !_isMajor),
                        child: NeuWell(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _isMajor
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: _isMajor
                                    ? NeuColors.tertiary
                                    : NeuColors.onSurfaceVariant,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Major',
                                style: AppTextStyles.bodyMd.copyWith(
                                  color: _isMajor
                                      ? NeuColors.onSurface
                                      : NeuColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _sectionLabel('LOCATION'),
                NeuCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: TextField(
                    controller: _locationController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: 'Add a place (optional)',
                      border: InputBorder.none,
                      hintStyle: AppTextStyles.bodyMd.copyWith(
                        color: NeuColors.onSurfaceVariant,
                      ),
                    ),
                    style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
                  ),
                ),
                const SizedBox(height: 24),
                if (ref.watch(remindersAvailableProvider)) ...[
                  _sectionLabel('REMINDER'),
                  NeuWell(
                    borderRadius: 14,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Column(
                      children: [
                        for (final lead in ReminderLead.values)
                          _buildReminderOption(lead),
                      ],
                    ),
                  ),
                ],
                if (_isEditing) ...[
                  const SizedBox(height: 24),
                  if (e!.isExported)
                    _buildExportedBadge()
                  else if (ref.watch(googleCalendarServiceProvider).available)
                    _buildExportButton(),
                ],
                const SizedBox(height: 32),
                _buildSaveButton(),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          text,
          style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
        ),
      );

  Widget _buildRow(IconData icon, String label, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: NeuColors.tertiaryContainer, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
          ),
          const Icon(Icons.chevron_right, color: NeuColors.onSurfaceVariant, size: 18),
        ],
      ),
    );
  }

  Widget _buildReminderOption(ReminderLead lead) {
    final selected = _reminder == lead;
    return GestureDetector(
      onTap: () => setState(() => _reminder = lead),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _reminderLabel(lead),
                style: AppTextStyles.bodyMd.copyWith(
                  color: selected ? NeuColors.primary : NeuColors.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check, color: NeuColors.primary, size: 18),
          ],
        ),
      ),
    );
  }

  String _reminderLabel(ReminderLead lead) => switch (lead) {
        ReminderLead.none => 'None',
        ReminderLead.halfHour => '30 minutes before',
        ReminderLead.oneHour => '1 hour before',
        ReminderLead.oneDay => '1 day before',
        ReminderLead.oneWeek => '1 week before',
      };

  Widget _buildExportButton() {
    return GestureDetector(
      onTap: _exporting ? null : _exportToGoogle,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: _exporting ? 0.6 : 1.0,
        child: NeuCard(
          padding: const EdgeInsets.symmetric(vertical: 14),
          color: NeuColors.surfaceContainer,
          child: Center(
            child: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: NeuColors.onSurface,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        color: NeuColors.onSurface,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Export to Google Calendar',
                        style: AppTextStyles.bodyMd.copyWith(
                          color: NeuColors.onSurface,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildExportedBadge() {
    return NeuWell(
      borderRadius: 14,
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_done_outlined, color: NeuColors.onSurfaceVariant, size: 18),
          const SizedBox(width: 10),
          Text(
            'Exported',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return GestureDetector(
      onTap: _saving ? null : _save,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: _saving ? 0.6 : 1.0,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: NeuColors.primaryContainer,
            borderRadius: BorderRadius.circular(16),
            boxShadow: _saving ? NeuShadows.pressed() : NeuShadows.extrudedSmall(),
          ),
          child: Center(
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: NeuColors.onPrimaryContainer,
                    ),
                  )
                : Text(
                    _isEditing ? 'Save Changes' : 'Create Event',
                    style: AppTextStyles.headlineSm.copyWith(
                      color: NeuColors.onPrimaryContainer,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: NeuColors.errorContainer,
          content: Text(
            'Add a title first',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onErrorContainer),
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    // Return the built event to the caller, which performs the API write.
    if (mounted) Navigator.of(context).pop(_buildEvent());
  }

  String _dateLabel(DateTime d) =>
      '${_weekdayShort(d.weekday)}, ${_monthShort(d.month)} ${d.day}, ${d.year}';

  String _timeLabel(DateTime d) {
    final hour = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final period = d.hour < 12 ? 'AM' : 'PM';
    return '$hour:${d.minute.toString().padLeft(2, '0')} $period';
  }

  String _weekdayShort(int w) =>
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][(w - 1) % 7];

  String _monthShort(int m) => const [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ][m - 1];
}
