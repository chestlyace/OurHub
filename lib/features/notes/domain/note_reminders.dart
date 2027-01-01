import 'note_page.dart';

/// A reminder that a phone schedules by itself: [at] that time, or from then
/// on with each [cadence].
typedef NoteReminder = ({
  String pageId,
  String title,
  String body,
  ReminderCadence? cadence,
  DateTime at,
});

/// The reminders of all pages that concern [myId]. The server's web push
/// follows the same rules (server/push/reminders.py).
List<NoteReminder> noteReminders(Iterable<NotePage> pages, int myId) => [
      for (final page in pages)
        if (!page.props.deleted && !page.props.isTemplate) ...[
          if (page.props.reminderCadence case final cadence?)
            (
              pageId: page.id,
              title: page.title,
              body: 'Reminder: ${page.title}',
              cadence: cadence,
              at: DateTime(
                page.createdAt.year,
                page.createdAt.month,
                page.createdAt.day,
                page.props.reminderHour,
                page.props.reminderMinute,
              ),
            ),
          for (final task in page.tasks)
            if (!task.done &&
                task.hasTime &&
                (task.personId == null || task.personId == myId))
              (
                pageId: page.id,
                title: page.title,
                body: task.text.isEmpty ? 'A task is due' : task.text,
                cadence: null,
                at: task.due!,
              ),
        ],
    ];

/// Something in the notes that the user is told about: a task they were given,
/// or a reply to their comment.
class NoteAlert {
  NoteAlert.fromJson(Json json)
      : rev = json['rev'] as int,
        pageId = json['page_id'] as String,
        _isTask = json['kind'] == 'task',
        _pageTitle = json['page_title'] as String? ?? '',
        _name = json['author_name'] as String? ?? 'Your partner',
        _text = json['text'] as String;

  final int rev;
  final String pageId;
  final bool _isTask;
  final String _pageTitle;
  final String _name;
  final String _text;

  static const _longest = 200;

  /// Worded like the server's web push (server/notes/alerts.py).
  ({String title, String body}) wording({required bool showText}) {
    if (!showText) {
      return (
        title: 'Twofold',
        body: _isTask ? 'You were given a task' : 'New reply to your comment',
      );
    }
    final text =
        _text.length > _longest ? _text.substring(0, _longest) : _text;
    return (
      title: _isTask ? '$_name gave you a task' : '$_name replied',
      body: [text, _pageTitle].where((part) => part.isNotEmpty).join(' · '),
    );
  }
}

/// What a notification about a page carries, for when it is tapped.
String notePayload(String pageId) => 'note-$pageId';

/// The page that a tapped notification is about, if any. Those of the server
/// name it in the same way.
String? pageOfNotification(String? tag) =>
    RegExp('^(?:note|page|task)-([0-9a-f-]{36})')
        .firstMatch(tag ?? '')
        ?.group(1);
