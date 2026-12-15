"""Exercise binding with synthetic data unrelated to the scored examples."""
import itertools
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from intent import plan, Refusal
from precision import predict
from select_word import choose_topic


def deterministic(app, goal, doc):
    def unexpected(*args):
        raise AssertionError("Unexpected inference")
    return plan(app, goal, doc, unexpected)


class Selectors(unittest.TestCase):
    def test_topic_confidence_and_order(self):
        for titles in itertools.permutations(["Lyric", "Shoe", "Fence"]):
            scores = {name: (4.0 if name == "Shoe" else -2.5) for name in titles}
            self.assertEqual(choose_topic(scores), "Shoe")
        self.assertEqual(choose_topic({"Red": -1, "Rose": -3}), "STOP")
        self.assertEqual(choose_topic({"Red": 4, "Rose": 3.5}), "STOP")
        self.assertEqual(choose_topic({"Red": 3, "Rose": 3}), "STOP")

    def test_positions(self):
        for count in range(2, 7):
            raw = " ".join(["Fern grows."] * count)
            for pos, qualifier in [(0, "first"), (1, "second"), (count-1, "last")]:
                for word in ("Fern", "grows"):
                    for op in ("Bold", "Italicize", "Replace"):
                        goal = f"{op} only the {qualifier} instance of {word}"
                        if op == "Replace":
                            goal += " with Lavender"
                        result, = deterministic("TextEdit", goal, raw)
                        self.assertEqual(result.index, pos*2 + 1 + int(word == "grows"))
        for goal in ("Bold the fourth occurrence of Put", "Replace the last instance of Put",
                     "Italicize Put", "Bold the sixth occurrence of Put with Stone"):
            with self.assertRaises(Refusal):
                deterministic("Pages", goal, "Put there. Put here.")

    def test_exchange(self):
        for first, second in [("Bird", "Salmon"), ("White", "Red"), ("Park", "Dune")]:
            for fields in itertools.permutations(["Colour", "Sign"]):
                for keys in [(first, second), (second, first)]:
                    for field in fields:
                        sheet = [["Tag", *fields], [keys[0], "Pink", "Star"], [keys[1], "Ochre", "Moon"]]
                        doc = "\n".join("\t".join(r) for r in sheet)
                        edits = deterministic("Numbers", f"Exchange the {field}s between {first} and {second}.", doc)
                        j = sheet[0].index(field)
                        sheet[1][j], sheet[2][j] = sheet[2][j], sheet[1][j]
                        expected = "\n".join("\t".join(r) for r in sheet)
                        self.assertEqual(predict(doc+"\n##", edits, "Numbers").split("##PLAN##")[1], expected+"\n##")

    def test_conflicts(self):
        doc = "Town\tCode\tMarker\nDover\tLime\tIce\nLyon\tPear\tSun"
        for clause in ["Swap the codes of Dover and Dover", "Swap the towns of Dover and Lyon",
                       "Exchange codes for Dover and Rome", "Swap codes of Dover and Lyon. Keep codes intact.",
                       "Swap codes of Dover and Lyon. Leave other alone.", "Swap codes of Dover and Lyon then email me"]:
            with self.assertRaises(Refusal):
                deterministic("Numbers", clause, doc)

    def test_role_and_subject(self):
        doc = "Ola bakes bread.\nMira counts stock.\nFlag appears blue."
        seen = []
        def choose(question, content):
            seen.append(content)
            return ("Ola", "blue")[len(seen)-1]
        edits = plan("Pages", "Make the name of the baker italic and change the flag color to green.", doc, choose)
        self.assertEqual([e.index for e in edits], [1, 9])
        self.assertEqual(seen[-1], "Flag appears blue.")
        with self.assertRaises(Refusal):
            plan("Pages", "Make the name of the baker bold.", doc, lambda *_: "bread")
        with self.assertRaises(Refusal):
            plan("Pages", "Switch the flag color to violet.", doc, lambda *_: "Flag")
        with self.assertRaises(Refusal):
            plan("Chrome", "Name the tea bookmark Work and call the garden bookmark Plants.",
                 "Green\nLeaves\nClimbing", lambda *_: "Green")


if __name__ == "__main__":
    unittest.main()
