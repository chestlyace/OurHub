import 'dart:math';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/notes/presentation/note_session.dart';

/// Random typing on two sides, each getting the other's changes now and then.
void main() {
  test('a task keeps its name while someone writes above it', () {
    const task = {'list': 'unchecked'};
    NotePage page(String above) => NotePage(
          id: 'a',
          props: NoteProps(const {}),
          content: Delta()
            ..insert('$above\nMilk')
            ..insert('\n', task)
            ..insert('Milk')
            ..insert('\n', task),
          createdAt: DateTime(2027),
          updatedAt: DateTime(2027),
        );
    List<Object> names(NotePage page) => page.tasks.map(page.idOf).toList();
    expect(names(page('Shopping')), names(page('Shop')));
    expect(names(page('Shop')).toSet(), hasLength(2));
  });

  test('two editors end up the same, however their changes cross', () {
    for (var seed = 0; seed < 400; seed++) {
      final random = Random(seed);
      final unsent = [Delta(), Delta()];
      final documents = [
        for (final i in [0, 1])
          NoteDocument(Delta()..insert('First line\nSecond line\n'),
              (change) => unsent[i] = unsent[i].compose(change)),
      ];
      final editors = [
        for (final document in documents)
          QuillController(
              document: document,
              selection: const TextSelection.collapsed(offset: 0)),
      ];
      var seen = documents[1].toDelta();

      void exchange() {
        final [a, b] = unsent;
        unsent
          ..[0] = Delta()
          ..[1] = Delta();
        documents[0].compose(a.transform(b, true), ChangeSource.remote);
        documents[1].compose(b.transform(a, false), ChangeSource.remote);
        final now = documents[1].toDelta();
        expect(now, documents[0].toDelta(), reason: 'seed $seed');

        // What a device does that missed several changes.
        final change = changeBetween(seen, now);
        final late = NoteDocument(seen, (_) {})
          ..compose(change, ChangeSource.remote);
        expect(late.toDelta(), now, reason: 'seed $seed');
        seen = now;
      }

      for (var step = 0; step < 60; step++) {
        if (step % 5 == 4) exchange();
        final i = random.nextInt(2);
        final editor = editors[i];
        final end = documents[i].length - 1;
        final at = random.nextInt(end + 1);
        final length = min(random.nextInt(6), end - at);
        if (random.nextBool()) documents[i].history.lastRecorded = 0;
        void type(int length, Object data, int after) => editor.replaceText(
            at, length, data, TextSelection.collapsed(offset: at + after));
        switch (random.nextInt(10)) {
          case 0 || 1:
            type(0, 'ab', 2);
          case 2:
            type(0, '😀', 2);
          case 3:
            editor.toggledStyle = const Style();
            type(0, '\n', 1);
          case 4:
            type(length, '', 0);
          case 5:
            type(length, Embeddable('person', '$i'), 1);
          case 6:
            editor.formatText(at, length + 1, Attribute.bold);
          case 7:
            editor.formatText(
                at,
                0,
                const [Attribute.unchecked, Attribute.checked, Attribute.h2]
                    .elementAt(random.nextInt(3)));
          case 8:
            editor.undo();
          default:
            editor.redo();
        }
      }
      exchange();
    }
  });
}
