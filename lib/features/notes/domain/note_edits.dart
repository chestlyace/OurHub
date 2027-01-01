import 'package:dart_quill_delta/dart_quill_delta.dart';

import 'note_page.dart';

/// Changes to whole lines. Each takes a page and returns the change to it.
///
/// A page always keeps its last line break, because the editor can't go without
/// one.

Delta setTicked(NoteTask task, {required bool done}) => Delta()
  ..retain(task.offset + task.length - 1)
  ..retain(1, {'list': done ? 'checked' : 'unchecked'});

/// Sets whom a task is for and when it is due, at the end of its line.
Delta setTaskDetails(Delta content, NoteTask task,
    {required int? personId, required String? due}) {
  final change = Delta()..retain(task.offset);
  for (final op in content
      .slice(task.offset, task.offset + task.length - 1)
      .toList()) {
    final data = op.data;
    data is Map &&
            (data.containsKey(NoteEmbed.person) ||
                data.containsKey(NoteEmbed.due))
        ? change.delete(1)
        : change.retain(op.length!);
  }
  if (personId != null) change.insert({NoteEmbed.person: '$personId'});
  if (due != null) change.insert({NoteEmbed.due: due});
  return change..trim();
}

/// What a line break needs to go from one kind of line to another.
Map<String, dynamic>? _between(
    Map<String, dynamic> from, Map<String, dynamic> to) {
  final change = {
    for (final key in from.keys)
      if (!to.containsKey(key)) key: null,
    for (final MapEntry(:key, :value) in to.entries)
      if (from[key] != value) key: value,
  };
  return change.isEmpty ? null : change;
}

Delta removeLine(Delta content, NoteLine line) {
  final lines = linesOf(content);
  final change = Delta()..retain(line.offset);
  if (line.end < lines.last.end) return change..delete(line.length);
  if (line.offset == 0) {
    return change
      ..delete(line.length - 1)
      ..retain(1, _between(line.attributes, const {}))
      ..trim();
  }
  // The line break before it goes instead of the last one.
  final before = lines[lines.length - 2];
  return Delta()
    ..retain(line.offset - 1)
    ..delete(line.length)
    ..retain(1, _between(line.attributes, before.attributes))
    ..trim();
}

/// Puts [line], a piece of a page with its line break, in front of the line
/// that starts at [offset], or at the end of the page.
Delta insertLine(Delta content, Delta line, int offset) {
  final last = linesOf(content).last;
  if (offset < last.end) {
    return (Delta()..retain(offset)).concat(line);
  }
  final length = lengthOf(line);
  final attributes = linesOf(line).single.attributes;
  return (Delta()..retain(last.end - 1))
      .concat(Delta()..insert('\n', last.attributes.orNull))
      .concat(line.slice(0, length - 1))
    ..retain(1, _between(last.attributes, attributes))
    ..trim();
}

extension on Map<String, dynamic> {
  Map<String, dynamic>? get orNull => isEmpty ? null : this;
}

/// Moves a line in front of the one that starts at [offset], or to the end.
Delta moveLine(Delta content, NoteLine line, int offset) {
  if (offset >= line.offset && offset <= line.end) return Delta();
  final moved = content.slice(line.offset, line.end);
  final removed = removeLine(content, line);
  final rest = content.compose(removed);
  final target = offset > line.offset ? offset - line.length : offset;
  return removed.compose(insertLine(rest, moved, target));
}

/// Keeps what is ticked at the bottom of its list, as in a shopping list.
Delta sortTicked(Delta content, int offset) {
  final lines = linesOf(content);
  final index = lines.indexWhere((line) => line.offset == offset);
  final line = lines[index];
  var first = index, end = index + 1;
  while (first > 0 && lines[first - 1].isTask) {
    first--;
  }
  while (end < lines.length && lines[end].isTask) {
    end++;
  }
  final others = lines.sublist(first, end)..remove(line);
  final firstDone = others.where((other) => other.isDone).firstOrNull;
  if (line.isDone) return moveLine(content, line, lines[end - 1].end);
  return firstDone == null || firstDone.offset > line.offset
      ? Delta()
      : moveLine(content, line, firstDone.offset);
}

/// The line that [position] is in.
NoteLine lineAt(Delta content, int position) {
  final lines = linesOf(content);
  return lines.firstWhere((line) => position < line.end,
      orElse: () => lines.last);
}

const addedMark = 'added', removedMark = 'removed';

/// [after] with what was added since [before] marked, and what was removed
/// still in it.
Delta markedChanges(Delta before, Delta after) {
  final marked = Delta();
  void add(Delta part, String? mark) {
    for (final op in part.toList()) {
      final data = op.data;
      if (mark == null || data is! String) {
        marked.push(op);
        continue;
      }
      // A line break can't be marked.
      for (final piece in data.splitMapJoin('\n',
          onMatch: (_) => '\u0000\n\u0000',
          onNonMatch: (text) => text).split('\u0000')) {
        if (piece.isEmpty) continue;
        marked.insert(piece,
            piece == '\n' ? op.attributes : {...?op.attributes, mark: true});
      }
    }
  }

  var old = 0, now = 0;
  for (final op in changeBetween(before, after).toList()) {
    final length = op.length!;
    if (op.isDelete) {
      add(before.slice(old, old += length), removedMark);
    } else {
      add(after.slice(now, now += length), op.isInsert ? addedMark : null);
      if (op.isRetain) old += length;
    }
  }
  add(after.slice(now), null);
  return marked;
}
