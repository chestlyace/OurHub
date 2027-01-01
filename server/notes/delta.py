"""The change format of the app's editor (Quill deltas): lists of operations.

Lengths count UTF-16 units, as Dart does. Inside this module every character of
a string is one unit, so that half an emoji, which typing can produce, is a
character like any other. As JSON text it stays plain ASCII.
"""

import json
import math
import re
from dataclasses import dataclass
from datetime import date, time

EMPTY = "[]"

_ASTRAL = re.compile("[\U00010000-\U0010ffff]")
_KINDS = ("insert", "retain", "delete")


class InvalidDelta(ValueError):
    pass


@dataclass(frozen=True)
class Task:
    text: str
    done: bool
    person: int | None = None
    due: date | None = None
    remind_at: time | None = None


def _split_pair(match: re.Match) -> str:
    code = ord(match[0]) - 0x10000
    return chr(0xD800 + (code >> 10)) + chr(0xDC00 + (code & 0x3FF))


def clean_text(units: str) -> str:
    """Text from this module as an ordinary string, without halves of emoji."""
    return units.encode("utf-16-le", "surrogatepass").decode("utf-16-le", "ignore")


def dumps(ops: list[dict]) -> str:
    return json.dumps(ops, separators=(",", ":"))


def parse(text: str) -> list[dict]:
    """Reads a delta, and refuses everything that isn't a well-formed one."""
    try:
        raw = json.loads(text)
    except (ValueError, RecursionError):
        raise InvalidDelta("not JSON")
    if not isinstance(raw, list):
        raise InvalidDelta("not a list")
    return [_operation(op) for op in raw]


def _operation(op) -> dict:
    kinds = [k for k in _KINDS if isinstance(op, dict) and k in op]
    if len(kinds) != 1 or set(op) - {kinds[0], "attributes"}:
        raise InvalidDelta("unknown operation")
    kind, value = kinds[0], op[kinds[0]]
    if kind == "insert":
        if isinstance(value, str) and value:
            value = _ASTRAL.sub(_split_pair, value)
        elif not (
            isinstance(value, dict)
            and len(value) == 1
            and all(isinstance(v, str) for v in value.values())
        ):
            raise InvalidDelta("unknown content")
    elif type(value) is not int or value <= 0:
        raise InvalidDelta("lengths must be positive")
    attributes = op.get("attributes") or {}
    if not isinstance(attributes, dict) or not all(
        v is None or isinstance(v, (str, int)) or isinstance(v, float) and math.isfinite(v)
        for v in attributes.values()
    ):
        raise InvalidDelta("unknown attributes")
    if kind == "insert":
        attributes = {k: v for k, v in attributes.items() if v is not None}
    return {kind: value, **({"attributes": attributes} if attributes else {})}


def _push(ops: list[dict], value, attributes: dict | None) -> None:
    """Adds to [ops], where text is in pieces: adding to a long text each time is slow."""
    attributes = attributes or {}
    last = ops[-1] if ops else None
    if (
        last
        and isinstance(value, str)
        and isinstance(last["insert"], list)
        and last.get("attributes", {}) == attributes
    ):
        last["insert"].append(value)
    else:
        value = [value] if isinstance(value, str) else value
        ops.append({"insert": value, **({"attributes": attributes} if attributes else {})})


def apply(content: list[dict], change: list[dict]) -> list[dict]:
    """The page [content] after [change]. Refuses a change that doesn't fit."""
    result: list[dict] = []
    index = offset = 0

    def take(length: int):
        """The next pieces of the content, up to [length] units."""
        nonlocal index, offset
        while length:
            if index == len(content):
                raise InvalidDelta("the change is longer than the page")
            value, attributes = content[index]["insert"], content[index].get("attributes")
            piece = value[offset : offset + length] if isinstance(value, str) else value
            size = len(piece) if isinstance(value, str) else 1
            length -= size
            offset += size
            if not isinstance(value, str) or offset == len(value):
                index, offset = index + 1, 0
            yield piece, attributes

    for op in change:
        if "insert" in op:
            _push(result, op["insert"], op.get("attributes"))
        elif "delete" in op:
            for _ in take(op["delete"]):
                pass
        else:
            news = op.get("attributes")
            for piece, attributes in take(op["retain"]):
                if news:
                    merged = {**(attributes or {}), **news}
                    attributes = {k: v for k, v in merged.items() if v is not None}
                _push(result, piece, attributes)
    while index < len(content):
        value = content[index]["insert"]
        _push(result, value[offset:] if offset else value, content[index].get("attributes"))
        index, offset = index + 1, 0
    for op in result:
        if isinstance(op["insert"], list):
            op["insert"] = "".join(op["insert"])
    if not result or not isinstance(result[-1]["insert"], str) or result[-1]["insert"][-1] != "\n":
        raise InvalidDelta("a page ends with a line break")
    return result


def embeds(ops: list[dict], kind: str) -> list[str]:
    return [
        op["insert"][kind]
        for op in ops
        if isinstance(op.get("insert"), dict) and kind in op["insert"]
    ]


def tasks(content: list[dict]) -> list[Task]:
    """The lines of a page that can be ticked."""
    found = []
    text, details = "", {}
    for op in content:
        value = op["insert"]
        if isinstance(value, dict):
            for kind, data in value.items():
                details.setdefault(kind, data)
            continue
        *lines, rest = value.split("\n")
        for line in lines:
            text += line
            state = op.get("attributes", {}).get("list")
            if state in ("checked", "unchecked"):
                found.append(_task(text, state == "checked", details))
            text, details = "", {}
        text += rest
    return found


def _task(text: str, done: bool, details: dict[str, str]) -> Task:
    person = details.get("person", "")
    due = remind_at = None
    try:
        day, _, at = details.get("due", "").partition(" ")
        due = date.fromisoformat(day)
        remind_at = time.fromisoformat(at) if at else None
    except ValueError:
        pass
    return Task(
        clean_text(text).strip().replace("\0", ""),
        done,
        int(person) if person.isascii() and person.isdigit() and len(person) < 19 else None,
        due,
        remind_at,
    )
