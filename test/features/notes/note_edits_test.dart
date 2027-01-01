import 'dart:math';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/notes/domain/note_edits.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/notes/domain/note_templates.dart';
import 'package:ourhub/features/notes/presentation/note_session.dart';

Delta page(List<String> lines) {
  final content = Delta();
  for (final line in lines) {
    final text = line.substring(1);
    if (text.isNotEmpty) content.insert(text);
    content.insert('\n', switch (line[0]) {
      'x' => {'list': 'checked'},
      '-' => {'list': 'unchecked'},
      '#' => {'header': 2},
      _ => null,
    });
  }
  return content;
}

/// Applies a change in the editor as well, which accepts less than a delta.
Delta apply(Delta content, Delta change) {
  final after = content.compose(change);
  if (change.isNotEmpty) {
    final document = NoteDocument(Delta.from(content), (_) {})
      ..compose(change, ChangeSource.local);
    expect(document.toDelta(), after);
  }
  return after;
}

void main() {
  test('lines can be removed, put back and moved anywhere', () {
    final random = Random(1);
    for (var round = 0; round < 2000; round++) {
      final lines = [
        for (var i = 0; i <= random.nextInt(5); i++)
          '${'x-# '[random.nextInt(4)]}${random.nextBool() ? 'line $i 😀' : ''}',
      ];
      final content = page(lines);
      final parsed = linesOf(content);
      final from = random.nextInt(lines.length);
      final to = random.nextInt(lines.length + 1);
      final reason = '$lines, $from to $to';

      final removed = apply(content, removeLine(content, parsed[from]));
      final rest = [...lines]..removeAt(from);
      expect(removed, page(rest.isEmpty ? [' '] : rest), reason: reason);
      if (rest.isNotEmpty) {
        final line = content.slice(parsed[from].offset, parsed[from].end);
        expect(apply(removed, insertLine(removed, line, parsed[from].offset)),
            content,
            reason: reason);
      }

      final target = to == lines.length ? parsed.last.end : parsed[to].offset;
      final moved = [...lines]
        ..insert(to, lines[from])
        ..removeAt(to <= from ? from + 1 : from);
      expect(apply(content, moveLine(content, parsed[from], target)),
          page(moved),
          reason: reason);
    }
  });

  test('what is ticked in a shopping list goes to the bottom of its shop', () {
    Delta tick(List<String> lines, int index, {required bool done}) {
      final content = page(lines);
      final line = linesOf(content)[index];
      final ticked = apply(
          content,
          setTicked(
              tasksOf(content).firstWhere((t) => t.offset == line.offset),
              done: done));
      return apply(ticked, sortTicked(ticked, line.offset));
    }

    expect(tick(['#Shop', '-Milk', '-Eggs', 'xTea', '#Market', '-Fish'], 1,
            done: true),
        page(['#Shop', '-Eggs', 'xTea', 'xMilk', '#Market', '-Fish']));
    expect(tick(['-Milk', 'xEggs', 'xTea'], 2, done: false),
        page(['-Milk', '-Tea', 'xEggs']));
    expect(tick(['-Milk', 'xEggs'], 1, done: false), page(['-Milk', '-Eggs']));
  });

  test('a task gets a person and a day, and loses them again', () {
    var content = page(['-Book flights', ' End']);
    void set(int? person, String? due) => content = apply(content,
        setTaskDetails(content, tasksOf(content).single, personId: person, due: due));
    set(7, '2027-04-02');
    set(8, '2027-04-03 09:30');
    final task = tasksOf(content).single;
    expect((task.text, task.personId, task.due, task.hasTime),
        ('Book flights', 8, DateTime(2027, 4, 3, 9, 30), true));
    set(null, null);
    expect(content, page(['-Book flights', ' End']));
  });

  test('every template opens in the editor, and can be made from a page', () {
    for (final template in noteTemplates) {
      final content = template.content(me: 'Ana', partner: 'Ben');
      expect(NoteDocument(Delta.from(content), (_) {}).toDelta(), content);
      expect(plainTextOf(content), isNot(contains('{')));
      expect(asTemplate(content), content);
    }
    final used = Delta()
      ..insert('Milk', {'comment-1': true, 'bold': true})
      ..insert({'due': '2027-01-01'})
      ..insert('\n', {'list': 'checked'});
    expect(
        asTemplate(used),
        Delta()
          ..insert('Milk', {'bold': true})
          ..insert('\n', {'list': 'unchecked'}));
  });
}
