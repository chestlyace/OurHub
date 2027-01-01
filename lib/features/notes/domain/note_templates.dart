import 'package:dart_quill_delta/dart_quill_delta.dart';

import 'note_page.dart';

/// What a new page starts with.
class NoteTemplate {
  const NoteTemplate(this.kind, this.name, this.description,
      this._lines,
      [this.props = const {}]);

  final String kind;
  final String name;
  final String description;
  final List<_Line> _lines;
  final Json props;

  Delta content({required String me, required String partner}) {
    final content = Delta();
    for (final line in _lines) {
      final text =
          line.text.replaceAll('{me}', me).replaceAll('{partner}', partner);
      if (text.isNotEmpty) content.insert(text);
      content.insert('\n', line.attributes);
    }
    return content;
  }
}

typedef _Line = ({String text, Map<String, dynamic>? attributes});

_Line _heading(String text) => (text: text, attributes: {'header': 2});
_Line _text(String text) => (text: text, attributes: null);
_Line _task([String text = '']) =>
    (text: text, attributes: {'list': 'unchecked'});
_Line _bullet([String text = '']) =>
    (text: text, attributes: {'list': 'bullet'});

const shoppingKind = 'shopping';

final blankPage = NoteTemplate('page', 'Blank page', 'An empty sheet',
    [_text('')]);

final noteTemplates = [
  blankPage,
  NoteTemplate(
    'goal',
    'Goal',
    'Why it matters, the steps, and a deadline',
    [_heading('Why it matters'), _text(''), _heading('Steps'), _task()],
    {'period': 'monthly'},
  ),
  NoteTemplate('todo', 'To-do list', 'Things to tick off', [_task()]),
  NoteTemplate(shoppingKind, 'Shopping list',
      'By shop, with what you have at the bottom', [
    _heading('Supermarket'),
    _task(),
    _heading('Market'),
    _task(),
    _heading('Pharmacy'),
    _task(),
  ]),
  NoteTemplate('trip', 'Trip', 'Dates, bookings, packing and places', [
    _heading('Dates'),
    _text(''),
    _heading('Bookings'),
    _task('Travel'),
    _task('Somewhere to stay'),
    _heading('Packing list'),
    _task('Passports and tickets'),
    _task('Chargers'),
    _task(),
    _heading('Places to see'),
    _bullet(),
  ]),
  NoteTemplate('date_night', 'Date night', 'Ideas, the plan, and a photo', [
    _heading('Ideas'),
    _bullet(),
    _heading('The plan'),
    _task('Choose a day'),
    _task('Book it'),
    _heading('A photo afterwards'),
    _text(''),
  ]),
  NoteTemplate('check_in', 'Weekly check-in', 'How the week was for each of you',
      [
    for (final question in [
      'What went well',
      'What was hard',
      'One thing for next week',
    ]) ...[
      _heading(question),
      _bullet('{me}: '),
      _bullet('{partner}: '),
    ],
  ]),
  NoteTemplate('meal_plan', 'Meal plan', 'Seven days and what to buy', [
    for (final day in [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
      'Sunday',
    ]) ...[
      _heading(day),
      _bullet(),
    ],
    _heading('Shopping list'),
    _task(),
  ]),
  NoteTemplate('study', 'Study notes', 'A passage or book, and what it says', [
    _heading('Passage or book'),
    _text(''),
    _heading('Notes'),
    _text(''),
    _heading('Questions'),
    _bullet(),
    _heading('Prayer points'),
    _task(),
  ]),
];

/// A page as the start of others: nothing is done, due or commented on.
Delta asTemplate(Delta content) {
  final template = Delta();
  for (final op in content.toList()) {
    final data = op.data;
    if (data is Map && data.containsKey(NoteEmbed.due)) continue;
    final attributes = {
      for (final MapEntry(:key, :value) in (op.attributes ?? const {}).entries)
        if (NoteComment.idOf(key) == null)
          key: key == 'list' && value == 'checked' ? 'unchecked' : value,
    };
    template.insert(data, attributes.isEmpty ? null : attributes);
  }
  return template;
}
