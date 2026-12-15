"""No live app, model or user path. Reopen saved bytes outside the editing code."""
import json
import re
from pathlib import Path
import sys
import tempfile
from threading import Lock
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from clarification import Request
from intent import Refusal
from precision import decide


class Sample:
    def __init__(self, path, initial):
        self.path = path
        self.lock = Lock()
        self.writes = 0
        self.set("first", initial)

    def set(self, identity, snapshot):
        staged = self.path.with_suffix(".tmp")
        staged.write_text(json.dumps([identity, snapshot]))
        staged.replace(self.path)

    def read(self):
        return tuple(json.loads(self.path.read_text()))

    def replace(self, expected, updated):
        with self.lock:
            if self.read() != expected:
                return False
            self.writes += 1
            self.set(expected[0], updated)
            return True


def unexpected(*args):
    raise AssertionError("A selector cannot break a tie")


class Conversation(unittest.TestCase):
    before = "Vera sews dresses.\nSage sews suits.\nPickup at dusk.\n##A|B|C|D|E|F|G|H|I"
    goal = "Move the pickup to noon and make the name of the tailor bold."
    question = "Which tailor do you mean, Vera or Sage?"

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name) / "document"
        self.doc = Sample(self.path, self.before)
        self.request = Request(self.doc, "Pages", self.goal, unexpected)

    def check(self, snapshot, writes=0, identity="first"):
        self.assertEqual(json.loads(self.path.read_bytes()), [identity, snapshot])
        self.assertEqual(self.doc.writes, writes)

    def test_one_turn_caller_stops(self):
        data, edits = decide("Pages", None, self.path.parent, self.goal, self.before.split("\n##")[0])
        self.assertEqual((data["stop"], edits), (self.question, []))
        self.check(self.before)

    def test_both_edits_once(self):
        self.assertEqual(self.request.start(), self.question)
        self.check(self.before)
        for reply in ["yes", "Vera and Sage", "Vera then bold suits", ""]:
            with self.assertRaises(Refusal):
                self.request.answer(reply)
            self.check(self.before)
        saved = self.request.answer(" vera ")
        self.assertEqual(saved, "Word 9 changed from dusk to noon.\nWord 1 (Vera) changed from A to Helvetica-Bold.")
        for retry in (self.request.start, lambda: self.request.answer("Vera"), lambda: self.request.answer("Sage")):
            with self.assertRaises(Refusal):
                retry()
        self.check("Vera sews dresses.\nSage sews suits.\nPickup at noon.\n##Helvetica-Bold|B|C|D|E|F|G|H|I", 1)

    def test_cancel(self):
        self.assertEqual(self.request.start(), self.question)
        self.request.cancel()
        with self.assertRaises(Refusal):
            self.request.answer("Sage")
        self.check(self.before)

    def test_changed_between_turns(self):
        for identity, changed in [
            ("first", self.before.replace("sews dresses", "sells dresses")),
            ("first", self.before.replace("dusk", "sunrise")),
            ("first", self.before.replace("|B|", "|Italic|")),
            ("second", self.before)
        ]:
            self.doc.set("first", self.before)
            request = Request(self.doc, "Pages", self.goal, unexpected)
            self.assertEqual(request.start(), self.question)
            self.doc.set(identity, changed)
            with self.assertRaisesRegex(Refusal, "changed"):
                request.answer("Vera")
            self.check(changed, identity=identity)

    def test_change_during_save(self):
        original = self.doc.replace
        def race(*args):
            self.doc.set("other", self.before)
            return original(*args)
        self.doc.replace = race
        self.request.start()
        with self.assertRaises(Refusal):
            self.request.answer("Sage")
        self.check(self.before, identity="other")

    def test_invalid_later_clause_blocks_whole_group(self):
        request = Request(self.doc, "Pages", self.goal + " Then email it.", unexpected)
        self.assertEqual(request.start(), self.question)
        with self.assertRaises(Refusal):
            request.answer("Sage")
        self.check(self.before)

    def test_existing_role_requests(self):
        # Use a fixed reader for one matched statement or a label and value.
        # Never pass a case, its expected fonts or its expected text to the actor.
        def select(question, text):
            words = re.findall("[A-Za-z]+", text)
            if question.startswith("Who"):
                return words[0]
            if question.startswith("What is the current"):
                return words[-1]
            if question.startswith("What is the item"):
                return words[1]
            self.fail("Unsupported selector")

        for source in ("complex.json", "compound.json", "advanced.json"):
            for case in json.loads(Path(__file__).with_name(source).read_text()):
                if "name of the" not in case["goal"].lower():
                    continue
                with self.subTest(case=case["id"]):
                    text = case["document"]
                    fonts = ["Plain"] * len(re.findall("[A-Za-z]+", text))
                    before = text + "\n##" + "|".join(fonts)
                    doc = Sample(self.path, before)
                    result = Request(doc, case["app"], case["goal"], select).start()
                    for index, font in case.get("fonts", {}).items():
                        fonts[int(index)-1] = font
                    expected = case["after"] + "\n##" + "|".join(fonts)
                    self.assertEqual(json.loads(self.path.read_bytes()), ["first", expected])
                    self.assertEqual(doc.writes, int(not case.get("refuse")))
                    self.assertEqual(result.count("?"), int(bool(case.get("refuse"))))

    def test_unverified_save_cannot_retry(self):
        replace = self.doc.replace
        def corrupt(expected, new):
            return replace(expected, new.replace("noon", "dawn"))
        self.doc.replace = corrupt
        self.request.start()
        with self.assertRaisesRegex(RuntimeError, "verify"):
            self.request.answer("Vera")
        with self.assertRaises(Refusal):
            self.request.answer("Vera")
        self.assertEqual(self.doc.writes, 1)

    def test_reversed_and_three_choices(self):
        self.doc.set("first", "Paz approves plans.\nKai approved maps.\nSam approves costs.\n##A|B|C|D|E|F|G|H|I")
        request = Request(self.doc, "TextEdit", "Bold the name of the approver and replace maps with charts.", unexpected)
        self.assertEqual(request.start(), "Which approver do you mean, Paz, Kai or Sam?")
        self.assertEqual(self.doc.writes, 0)
        request.answer("Kai")
        self.check("Paz approves plans.\nKai approved charts.\nSam approves costs.\n##A|B|C|Helvetica-Bold|E|F|G|H|I", 1)

    def test_role_and_name_must_be_supported(self):
        for first in ("Sage sews dresses.", "Ron once worked as a tailor.", "Sue no longer sews clothes.",
                      "Luz and Eva sew dresses.", "Formerly a tailor, Jean pilots planes.",
                      "Luz crafts gowns.", "Marla does alterations."):
            self.doc.set("first", self.before.replace("Vera sews dresses.", first))
            with self.assertRaises(Refusal):
                Request(self.doc, "Pages", self.goal, unexpected).start()
            self.assertEqual(self.doc.writes, 0)

    def test_four_edits_and_second_answer(self):
        initial = "Pip is a chef. May cooks soup.\nLunch at noon.\nSign appears blue.\n##A|B|C|D|E|F|G|H|I|J|K|L|M"
        self.doc.set("first", initial)
        calls = []
        def select(question, line):
            calls.append((question, line))
            return line.split()[-1].rstrip(".")
        goal = ("Set the sign color to red. Bold the name of the chef. "
                "Change soup to pie and move lunch to midnight.")
        request = Request(self.doc, "TextEdit", goal, select)
        self.assertEqual(request.start(), "Which chef do you mean, Pip or May?")
        self.check(initial)
        self.assertEqual(len(request.answer("May").splitlines()), 4)
        self.assertEqual(len(calls), 1)
        self.check("Pip is a chef. May cooks pie.\nLunch at midnight.\nSign appears red."
                   "\n##A|B|C|D|Helvetica-Bold|F|G|H|I|J|K|L|M", 1)

    def test_clear_name(self):
        request = Request(self.doc, "Pages", "Bold Sage and move the pickup to noon.", unexpected)
        self.assertIn("Word 4 (Sage)", request.start())
        self.check("Vera sews dresses.\nSage sews suits.\nPickup at noon.\n##A|B|C|Helvetica-Bold|E|F|G|H|I", 1)

    def test_different_verbs_and_role_assignment(self):
        self.doc.set("first", "Ari stitches silk. Eli is a tailor.\nWedding at dawn.\n##A|B|C|D|E|F|G|H|I|J")
        request = Request(self.doc, "TextEdit", "Italicize the name of the tailor. Move wedding to dusk.", unexpected)
        self.assertEqual(request.start(), "Which tailor do you mean, Ari or Eli?")
        self.assertEqual(self.doc.writes, 0)
        request.answer("Eli")
        self.check("Ari stitches silk. Eli is a tailor.\nWedding at dusk.\n##A|B|C|Helvetica-Oblique|E|F|G|H|I|J", 1)


if __name__ == "__main__":
    unittest.main()
