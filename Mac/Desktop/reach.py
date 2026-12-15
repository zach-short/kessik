"""Resolve literal edits from a request, without consulting any task fixtures."""
import re

TOKEN = r"([A-Za-z]+)"
OBJECT = r"(?:(?:the\s+)?(?:word|name|term|command|text|phrase|value)\s+)?"
STYLE = {"bold": "bold", "italics": "italic", "italic": "italic", "inline code": "code"}


def explicit(goal):
    # Only a complete, unqualified single edit is eligible. Match captures retain case.
    text = " ".join(goal.strip().split())
    text = re.sub(r"(?:[.]?\s+(?:and |then )?save(?: the [a-z]+)?)?[.]?$", "", text, flags=re.I)
    for pattern in (
        rf"replace {OBJECT}{TOKEN} with {TOKEN}",
        rf"(?:move|change|update|switch|reschedule) (?:[a-z]+ ){{0,8}}from {TOKEN} to {TOKEN}",
        rf"(?:rename|change) {OBJECT}{TOKEN} to {TOKEN}",
    ):
        match = re.fullmatch(pattern, text, re.I | re.ASCII)
        if match:
            return "replace " + " ".join(match.groups())
    match = re.fullmatch(rf"(?:make|format|set|put) {OBJECT}{TOKEN} (?:as |in )?(bold|italic|italics|inline code)", text,
                         re.I | re.ASCII)
    if match:
        return f"{STYLE[match[2].lower()]} {match[1]}"
    match = re.fullmatch(rf"(bold|italicize|italicise) {OBJECT}{TOKEN}", text, re.I | re.ASCII)
    if match:
        return ("bold " if match[1].lower() == "bold" else "italic ") + match[2]
    return None


def resolve(goal, document, proposal):
    """A named operand outranks a conflicting guess. Never dispatch a second action."""
    bound = explicit(goal)
    if bound is None:
        return proposal, "model"
    word = bound.split()[1]
    if len(re.findall(rf"(?<!\w){re.escape(word)}(?!\w)", document)) != 1:
        return "stop", "ambiguous"
    return bound, "confirmed" if proposal == bound else "literal"
