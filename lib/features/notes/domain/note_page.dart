import 'dart:convert';

import 'package:dart_quill_delta/dart_quill_delta.dart';

typedef Json = Map<String, dynamic>;

Delta deltaFromJson(String json) => Delta.fromJson(jsonDecode(json) as List);

String deltaToJson(Delta delta) => jsonEncode(delta.toJson());

/// The change that makes [to] out of [from], two whole pages.
///
/// It never adds anything after the last line break, where the editor can't
/// have text.
Delta changeBetween(Delta from, Delta to) {
  if (from.isEmpty) return to;
  final end = lengthOf(from) - 1, newEnd = lengthOf(to) - 1;
  final change = from.slice(0, end).diff(to.slice(0, newEnd));
  final reached = change
      .toList()
      .fold(0, (sum, op) => op.isInsert ? sum : sum + op.length!);
  return (change..retain(end - reached))
      .concat(from.slice(end).diff(to.slice(newEnd)))
    ..trim();
}

/// How many characters a page has.
int lengthOf(Delta page) =>
    page.toList().fold(0, (sum, op) => sum + op.length!);

/// Halves of emoji, which editing can leave, can't be sent outside a delta.
String cleanText(String text) => text.replaceAll(
    RegExp(
        r'[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]|\x00'),
    '');

enum NotePeriod { weekly, monthly, yearly }

enum ReminderCadence { daily, weekly, monthly }

/// What a page has besides its text, in the server's format.
extension type const NoteProps(Json json) {
  String get title => json['title'] as String? ?? '';
  String get kind => json['kind'] as String? ?? 'page';

  /// Null when the page belongs to both.
  int? get ownerId => json['owner_id'] as int?;
  NotePeriod? get period =>
      NotePeriod.values.asNameMap()[json['period'] as String?];
  DateTime? get deadline => DateTime.tryParse(json['deadline'] as String? ?? '');
  ReminderCadence? get reminderCadence =>
      ReminderCadence.values.asNameMap()[json['reminder_cadence'] as String?];
  int get reminderHour => json['reminder_hour'] as int? ?? 9;
  int get reminderMinute => json['reminder_minute'] as int? ?? 0;
  bool get isTemplate => json['is_template'] as bool? ?? false;
  bool get deleted => json['deleted'] as bool? ?? false;
}

/// A line of a page that can be ticked.
class NoteTask {
  const NoteTask({
    required this.offset,
    required this.length,
    required this.text,
    required this.done,
    this.personId,
    this.due,
    this.hasTime = false,
  });

  /// Where the line starts in the page, and its length with the line break.
  final int offset;
  final int length;
  final String text;
  final bool done;

  /// Null when it is for both.
  final int? personId;

  /// The day, and the time to remind at if [hasTime].
  final DateTime? due;
  final bool hasTime;
}

/// The kinds of things that can stand in a page's text besides characters.
abstract final class NoteEmbed {
  static const person = 'person';
  static const due = 'due';
  static const page = 'page';
  static const image = 'image';
}

String formatDue(DateTime due, {required bool hasTime}) {
  final text = due.toIso8601String();
  return hasTime
      ? '${text.substring(0, 10)} ${text.substring(11, 16)}'
      : text.substring(0, 10);
}

/// A line of a page, which ends with a line break.
class NoteLine {
  NoteLine(this.offset, this.length, this.text, this.embeds, this.attributes);

  final int offset;
  final int length;
  final String text;
  final Map<String, String> embeds;

  /// Those of its line break, which say what kind of line it is.
  final Map<String, dynamic> attributes;

  int get end => offset + length;
  bool get isTask => isDone || attributes['list'] == 'unchecked';
  bool get isDone => attributes['list'] == 'checked';
}

List<NoteLine> linesOf(Delta content) {
  final lines = <NoteLine>[];
  var start = 0, position = 0;
  final text = StringBuffer();
  var embeds = <String, String>{};
  for (final op in content.toList()) {
    final data = op.data;
    if (data is Map) {
      for (final MapEntry(:key, :value) in data.entries) {
        embeds.putIfAbsent('$key', () => '$value');
      }
      position++;
      continue;
    }
    final parts = (data as String).split('\n');
    for (final (i, part) in parts.indexed) {
      text.write(part);
      position += part.length;
      if (i == parts.length - 1) break;
      position++;
      lines.add(NoteLine(start, position - start, text.toString(), embeds,
          op.attributes ?? const {}));
      start = position;
      text.clear();
      embeds = {};
    }
  }
  return lines;
}

NoteTask _toTask(NoteLine line) {
  final due = line.embeds[NoteEmbed.due] ?? '';
  final date = DateTime.tryParse(due);
  return NoteTask(
    offset: line.offset,
    length: line.length,
    text: cleanText(line.text).trim(),
    done: line.isDone,
    personId: int.tryParse(line.embeds[NoteEmbed.person] ?? ''),
    due: date,
    hasTime: date != null && due.length > 10,
  );
}

List<NoteTask> tasksOf(Delta content) => [
      for (final line in linesOf(content))
        if (line.isTask) _toTask(line),
    ];

/// The page's words, one line after the other.
String plainTextOf(Delta content) =>
    cleanText([for (final line in linesOf(content)) '${line.text.trim()}\n'].join());

class NotePage {
  NotePage({
    required this.id,
    required this.props,
    required this.content,
    required this.updatedAt,
    required this.createdAt,
    this.updatedBy,
    this.sendError,
  });

  final String id;
  final NoteProps props;
  final Delta content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? updatedBy;

  /// Why the server refused the last change, if it did.
  final String? sendError;

  late final List<NoteTask> tasks = tasksOf(content);
  late final String text = plainTextOf(content);

  String get title {
    final title = props.title.trim();
    return title.isEmpty ? 'Untitled' : title;
  }

  /// Names a task by its words, because its place changes while someone writes
  /// above it.
  Object idOf(NoteTask task) => (
        id,
        task.text,
        tasks
            .where((t) => t.text == task.text && t.offset < task.offset)
            .length,
      );

  int get doneCount => tasks.where((task) => task.done).length;
}

class NoteComment {
  NoteComment.fromJson(Json json)
      : id = json['id'] as String,
        pageId = json['page_id'] as String,
        parentId = json['parent_id'] as String?,
        authorId = json['author_id'] as int?,
        text = json['text'] as String,
        quote = json['quote'] as String? ?? '',
        resolved = json['resolved'] as bool? ?? false,
        createdAt = DateTime.parse(json['created_at'] as String).toLocal();

  final String id;
  final String pageId;

  /// The comment this one answers.
  final String? parentId;
  final int? authorId;
  final String text;
  final String quote;
  final bool resolved;
  final DateTime createdAt;

  /// Marks the words in the page that the comment is about.
  String get attribute => attributeFor(id);

  static const _prefix = 'comment-';

  static String attributeFor(String id) => '$_prefix$id';

  static String? idOf(String attribute) =>
      attribute.startsWith(_prefix) ? attribute.substring(_prefix.length) : null;
}
