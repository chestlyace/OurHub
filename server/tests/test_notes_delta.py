import json
from datetime import date, time

import pytest

from notes import delta
from notes.delta import InvalidDelta, Task, apply, dumps, parse


def changed(content, change):
    return json.loads(dumps(apply(parse(json.dumps(content)), parse(json.dumps(change)))))


def test_text_is_inserted_deleted_and_formatted():
    content = [{"insert": "Lisbon trip\n"}]
    assert changed(content, [{"retain": 6}, {"insert": " city"}]) == [
        {"insert": "Lisbon city trip\n"}
    ]
    assert changed(content, [{"delete": 7}]) == [{"insert": "trip\n"}]
    assert changed(content, [{"retain": 6, "attributes": {"bold": True}}]) == [
        {"insert": "Lisbon", "attributes": {"bold": True}},
        {"insert": " trip\n"},
    ]


def test_removing_a_format_joins_the_text_again():
    content = [{"insert": "a", "attributes": {"bold": True}}, {"insert": "b\n"}]
    assert changed(content, [{"retain": 1, "attributes": {"bold": None}}]) == [{"insert": "ab\n"}]


def test_embeds_count_as_one():
    content = [{"insert": "a"}, {"insert": {"person": "7"}}, {"insert": "b\n"}]
    assert changed(content, [{"retain": 1}, {"delete": 1}]) == [{"insert": "ab\n"}]
    assert changed(content, [{"retain": 2}, {"insert": "x"}]) == [
        {"insert": "a"}, {"insert": {"person": "7"}}, {"insert": "xb\n"},
    ]


def test_lengths_count_utf16_units_and_an_emoji_can_be_changed_by_half():
    content = [{"insert": "😀!\n"}]
    assert changed(content, [{"retain": 2}, {"insert": "x"}]) == [{"insert": "😀x!\n"}]
    # What the editor sends when 😀 is replaced by 😁: they share their first half.
    half = '[{"retain":1},{"insert":"\\ude01"},{"delete":1}]'
    result = dumps(apply(parse(json.dumps(content)), parse(half)))
    assert json.loads(result) == [{"insert": "😁!\n"}]
    assert result.isascii()


@pytest.mark.parametrize(
    "change",
    [
        "nonsense", "{}", "[1]", "[{}]", '[{"insert":""}]', '[{"insert":5}]', '[{"retain":0}]',
        '[{"retain":-1}]', '[{"retain":true}]', '[{"delete":1.5}]', '[{"insert":"a","retain":1}]',
        '[{"insert":"a","extra":1}]', '[{"insert":{"a":"b","c":"d"}}]', '[{"insert":{"a":{}}}]',
        '[{"retain":1,"attributes":{"a":{}}}]', "[" * 100_000,
    ],
)
def test_malformed_changes_are_refused(change):
    with pytest.raises(InvalidDelta):
        parse(change)


@pytest.mark.parametrize("change", [[{"retain": 9}], [{"delete": 9}], [{"retain": 1}, {"delete": 1}]])
def test_changes_that_do_not_fit_are_refused(change):
    with pytest.raises(InvalidDelta):
        changed([{"insert": "a\n"}], change)


def test_tasks_are_read_with_their_details():
    content = parse(json.dumps([
        {"insert": "To book\nFlights"},
        {"insert": "\n", "attributes": {"list": "checked"}},
        {"insert": "Airport 😀 transfer "},
        {"insert": {"person": "7"}},
        {"insert": {"due": "2027-04-02 09:30"}},
        {"insert": "\n", "attributes": {"list": "unchecked"}},
        {"insert": {"due": "someday"}},
        {"insert": "Bullet"},
        {"insert": "\n", "attributes": {"list": "bullet"}},
        {"insert": "Milk"},
        {"insert": "\n", "attributes": {"list": "unchecked", "indent": 1}},
    ]))
    assert delta.tasks(content) == [
        Task("Flights", True),
        Task("Airport 😀 transfer", False, 7, date(2027, 4, 2), time(9, 30)),
        Task("Milk", False),
    ]
