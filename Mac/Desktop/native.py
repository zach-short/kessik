"""Translate one untrusted command to bounded operations within the study apps."""
import json
import re
import subprocess
import sys
import time


def parse(answer, goal):
    match = re.fullmatch(r"(replace|mark|bold|italic|code) ([A-Za-z]+)(?: ([A-Za-z]+))?", answer.strip())
    if not match:
        return None
    verb, first, second = match.groups()
    if (verb in {"replace", "mark"}) != (second is not None):
        return None
    # Only literal edit operands and labels explicitly present in the request.
    terms = re.findall("[A-Za-z]+", goal)
    if first not in terms or (verb == "replace" and second not in terms):
        return None
    return verb, first, second


def plan(t, emit, text):
    goal = t.record["goal"]
    start = time.perf_counter()
    emit(dict(goal=goal, document=text))
    response = json.loads(sys.stdin.readline())
    response.update(seconds=time.perf_counter() - start, document=text)
    t.record["plan"] = response
    result = parse(response["answer"], goal)
    if not result:
        t.block("invalid plan")
    return result


def edit(t, emit, editor):
    original = editor.toPlainText()
    verb, word, replacement = plan(t, emit, original)
    if verb == "mark" or original.count(word) != 1:
        t.block("ambiguous edit")
    cursor = editor.document().find(word)
    if cursor.isNull() or cursor.selectedText() != word or not editor.viewport().rect().contains(editor.cursorRect(cursor)):
        t.block("target absent")
    style = {"bold": "bold", "italic": "italic", "code": "inline code"}.get(verb)
    end = editor.cursorRect(cursor)
    cursor.setPosition(cursor.selectionStart())
    return end.united(editor.cursorRect(cursor)).center(), style, replacement


def mark(t, emit, source, executable, canvas, core, width, height):
    words = json.loads(subprocess.check_output([executable], input=source, timeout=10))
    rows = []
    for token in sorted(words, key=lambda o: o["y"]):
        if not rows or abs(token["y"] - rows[-1][0]["y"]) > 0.014:
            rows.append([])
        rows[-1].append(token)
    text = "\n".join(" ".join(o["word"] for o in sorted(row, key=lambda x: x["x"])) for row in rows)
    verb, label, word = plan(t, emit, text)
    found = [w for w in words if w["word"].strip(".,:;") == word]
    if verb != "mark" or len(found) != 1:
        t.block("ambiguous annotation")
    pos = core.QPointF(found[0]["x"] * width, found[0]["y"] * height)
    return label, canvas.transform_image_point_to_widget(point=pos).toPoint()
