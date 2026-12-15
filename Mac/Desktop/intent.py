"""Bind trusted actions to a current snapshot. No task files or expected results."""
from dataclasses import asdict, dataclass
import re

from reach import explicit

WORD = r"([A-Za-z]+)"
FLAGS = re.I | re.ASCII


class Refusal(ValueError):
    pass


def require(ok):
    if not ok:
        raise Refusal("Missing, conflicting or ambiguous operand")


def unique(values):
    values = list(values)
    require(len(values) == 1)
    return values[0]


@dataclass(frozen=True)
class Edit:
    # Index is one-based, either a word, a scene node or a row-major cell.
    index: int
    verb: str
    old: str
    new: str = ""
    cell: str = ""

    def record(self):
        return asdict(self)

    def command(self):
        return " ".join(filter(None, (self.verb, self.old, self.new)))


def table_rows(document):
    rows = [line.split("\t") for line in document.splitlines()]
    require(len(rows) > 1 and 1 < len(rows[0]) <= 26)
    width = len(rows[0])
    require(all(len(row) == width and all(re.fullmatch(WORD, v) for v in row) for row in rows))
    headers = [v.lower() for v in rows[0]]
    keys = [r[0].lower() for r in rows[1:]]
    require(len(set(headers)) == width and len(set(keys)) == len(keys))
    return rows, headers, keys


def field_index(headers, field):
    name = field.lower()
    return unique(i for i, h in enumerate(headers) if i and name in (h, h + "s"))


def exchange_fields(request, document):
    # Resolve both sides and any preservation clause against the same table.
    swap = re.fullmatch(
        rf"(?:swap|exchange) (?:the )?{WORD} (?:of|between|for) {WORD} and {WORD}"
        rf"(?:[.,] (?:leave|keep) (?:the )?{WORD} (?:alone|unchanged|intact))?", request, FLAGS)
    if not swap:
        return None
    rows, headers, keys = table_rows(document)
    field, left, right, protected = swap.groups()
    c = field_index(headers, field)
    if protected:
        require(field_index(headers, protected) != c)
    a, b = [unique(i for i, k in enumerate(keys, 1) if k == key.lower()) for key in (left, right)]
    require(a != b and rows[a][c] != rows[b][c])
    return [Edit(i * len(headers) + c + 1, "replace", rows[i][c], rows[j][c], f"{chr(65+c)}{i+1}")
            for i, j in [(a, b), (b, a)]]


def table_edit(request, document):
    rows, headers, keys = table_rows(document)
    width = len(headers)
    literal = re.fullmatch(rf"replace {WORD} with {WORD}", request, FLAGS)
    if literal:
        old, new = literal.groups()
        r, c = unique((r, c) for r, values in enumerate(rows)
                      for c, value in enumerate(values) if value.lower() == old.lower())
        require(r > 0 and c > 0)
    else:
        change = re.fullmatch(rf"(?:set|change|update) (?:the )?{WORD} {WORD}(?: from {WORD})? to {WORD}",
                              request, FLAGS)
        move = re.fullmatch(rf"move (?:the )?{WORD} {WORD} to {WORD} {WORD}", request, FLAGS)
        if change:
            key, header, old, new = change.groups()
        elif move:
            key, category, header, new = move.groups()
            require(category.lower() == headers[0])
            old = None
        else:
            raise Refusal("No authorized cell change")
        r = unique(i for i, name in enumerate(keys, 1) if name == key.lower())
        c = unique(i for i, field in enumerate(headers) if i > 0 and field == header.lower())
        require(old is None or rows[r][c] == old)
    require(new != rows[r][c])
    return Edit(r * width + c + 1, "replace", rows[r][c], new, f"{chr(65+c)}{r+1}")


ORDINALS = "first second third fourth fifth sixth seventh eighth ninth tenth".split()


def ordinal_edit(request, document):
    action = re.fullmatch(
        rf"(bold|italicize|replace) (?:only )?(?:the )?{WORD} (?:occurrence|instance|mention) of {WORD}"
        rf"(?: with {WORD})?", request, FLAGS)
    if not action:
        return None
    verb, sequence, old, new = action.groups()
    verb, sequence = verb.lower(), sequence.lower()
    require((verb == "replace") == bool(new) and old != new)
    indices = [i for i, word in enumerate(re.findall(WORD, document), 1) if word == old]
    require(indices and (sequence in ORDINALS or sequence == "last"))
    offset = ORDINALS.index(sequence) if sequence != "last" else -1
    require(offset < len(indices))
    return Edit(indices[offset], "italic" if verb == "italicize" else verb, old, new or "")


def text_action(app, request, document, select):
    if app == "Chrome":
        request = re.sub(r"^in the bookmark title, ", "", request, flags=FLAGS)
        about = re.fullmatch(rf"(?:call|name) the {WORD} bookmark {WORD}", request, FLAGS)
        if about:
            titles = document.splitlines()
            require(all(re.fullmatch(WORD, item) for item in titles))
            title = select(f"Which of {', '.join(titles)} is most closely related to {about[1]}?", document)
            require(title in titles)
            return "replace", title, about[2]
    elif app in ("TextEdit", "Pages"):
        request = re.sub(r" in the (?:handout|document|letter|memo)$", "", request, flags=FLAGS)
        role = re.fullmatch(rf"(?:make|format) the name of the {WORD} (?:in )?(bold|italic)", request, FLAGS)
        if role:
            lines = [line for line in document.splitlines() if re.match(r"^[A-Z][a-z]+ [a-z]+ .+", line)]
            require(lines)
            name = select(f"Who is the {role[1]}? Answer with the person's name.", "\n".join(lines))
            unique(line for line in lines if line.split()[0] == name)
            return role[2].lower(), name, ""
        attribute = re.fullmatch(rf"(?:change|switch|set|update) the {WORD} {WORD} to {WORD}", request, FLAGS)
        if attribute:
            subject, field, new = attribute.groups()
            line = unique(s for s in document.splitlines() if subject.lower() in re.findall(WORD, s.lower()))
            value = select(f"What is the current {field} of the {subject}?", line)
            require(value in re.findall(WORD, line) and value.lower() not in (subject.lower(), field.lower()))
            return "replace", value, new
        style = re.fullmatch(rf"use (bold|italics?) for {WORD}", request, FLAGS)
        give = re.fullmatch(rf"give {WORD} (bold|italic) type", request, FLAGS)
        if style or give:
            kind, word = style.groups() if style else give.groups()[::-1]
            return kind.lower().rstrip("s"), word, ""
        indirect = re.fullmatch(
            r"(?:make|emphasize|format) (the (?:name of the person who|thing|item|person who) [a-z ]+?) (?:in )?(bold|italic)",
            request, FLAGS)
        if indirect:
            # Require one line with the most matching nontrivial request words.
            terms = set(re.findall(r"[a-z]+", indirect[1].lower())) - {
                "the", "who", "name", "person", "thing", "item", "must", "of", "a", "to", "is"}
            lines = document.splitlines()
            scores = [len(terms.intersection(re.findall(r"[a-z]+", s.lower()))) for s in lines]
            require(scores and max(scores) > 0)
            line = unique(s for s, score in zip(lines, scores) if score == max(scores))
            word = select("What is " + indirect[1] + "?", line)
            require(word in re.findall(WORD, line))
            return indirect[2].lower(), word, ""
    elif app == "Godot":
        nodes = [label.split() for label in document.splitlines()]
        require(all(len(node) == 2 for node in nodes))
        role = re.fullmatch(rf"rename the {WORD} to {WORD}", request, FLAGS)
        named = re.fullmatch(rf"give the {WORD} named {WORD} the new name {WORD}", request, FLAGS)
        if role:
            return "replace", unique(n for kind, n in nodes if kind.lower() == role[1].lower()), role[2]
        if named:
            require([named[1].upper(), named[2]] in nodes)
            return "replace", named[2], named[3]
    else:
        raise Refusal("Unknown app")
    # Restrict the inherited open-ended 'from' grammar to a single descriptor.
    require(not re.search(r"\bfrom\b", request, FLAGS) or
            re.fullmatch(rf"change (?:the )?[a-z]+ from {WORD} to {WORD}", request, FLAGS))
    action = explicit(request)
    require(action)
    verb, old, *tail = action.split()
    require(verb in ({"replace", "bold", "italic"} if app in ("Pages", "TextEdit") else {"replace"}))
    return verb, old, tail[0] if tail else ""


def plan(app, goal, document, select):
    request = " ".join(goal.split())
    request = re.sub(r"(?:[.]? (?:and |then )?save(?: the [a-z]+)?)?[.]?$", "", request, flags=FLAGS)
    require(not re.search(r"\b(?:not|never|except|unless|ignore|instead|if|without|or|skip)\b", request, FLAGS))
    if app == "Numbers":
        swap = exchange_fields(request, document)
        if swap:
            return swap
    parts = re.split(r"(?:[.] |,? (?:and then|then|and) )", request, flags=FLAGS)
    require(1 <= len(parts) <= 4)
    edits = []
    for part in parts:
        if app == "Numbers":
            edit = table_edit(part, document)
        elif app in ("TextEdit", "Pages") and (positional := ordinal_edit(part, document)):
            edit = positional
        else:
            verb, old, new = text_action(app, part, document, select)
            require(re.fullmatch(WORD, old) and new != old)
            if app == "Godot":
                words = [node.split()[1] for node in document.splitlines()]
                require(new not in words)
            else:
                words = re.findall(WORD, document)
            index = unique(i for i, value in enumerate(words, 1) if value.lower() == old.lower())
            require(words[index-1] == old)
            edit = Edit(index, verb, old, new)
        require(all(other.index != edit.index and not (edit.new and edit.new == other.new and app == "Godot")
                    for other in edits))
        edits.append(edit)
    return edits
