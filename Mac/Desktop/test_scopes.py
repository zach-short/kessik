"""Alternate names, word positions, row orders and negative controls."""
import itertools
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from intent import plan, Refusal
from precision import compound_score, predict
from transfer import updated_titles


def direct(app, request, text):
    def unexpected(*args):
        raise AssertionError("Unnecessary model call")
    return plan(app, request, text, unexpected)


class ScopeTests(unittest.TestCase):
    def test_named_scopes(self):
        for words in itertools.permutations(["Cedar", "Maple", "Aspen"]):
            for target in words:
                items = [w + " paths" for w in words]
                start = "\n".join(items)
                edits = direct("Chrome", f"Change paths to outlets only in the {target} bookmark.", start)
                items[words.index(target)] = target + " outlets"
                self.assertEqual(updated_titles(edits, start), items)
                self.assertIsNone(updated_titles(edits, start.replace("paths", "trails")))
                self.assertIsNone(updated_titles(edits * 2, start))
                edits = direct("TextEdit", f"Bold paths in the line about {target}.", start)
                self.assertEqual(edits[0].index, 2 * words.index(target) + 2)

    def test_fields(self):
        for column in ["Brush", "Fox", "Glass", "Patch", "Quiz"]:
            for headers in [(column, "Name"), ("Name", column)]:
                for keys in [("Finch", "Duck"), ("Duck", "Finch")]:
                    rows = [{"Name": "Nola", column: "Mauve"}, {"Name": "Mila", column: "Lime"}]
                    def table():
                        return "\n".join(["\t".join(("Bird", *headers))] +
                                         ["\t".join([k, *(r[h] for h in headers)]) for k, r in zip(keys, rows)])
                    doc = table()
                    suffix = "es" if column != "Quiz" else "zes"
                    request = f"Exchange names for Finch and Duck then set both {column}{suffix} to Ivory"
                    if column == "Quiz":
                        with self.assertRaises(Refusal):
                            direct("Numbers", request, doc)
                        continue
                    edits = direct("Numbers", request, doc)
                    rows.reverse()
                    for row in rows:
                        row[column] = "Ivory"
                    self.assertTrue(predict(doc + "\n##", edits, "Numbers").endswith("##PLAN##" + table() + "\n##"))

    def test_anchored_name_and_time(self):
        start = "Ina stitches leather. Jade mends silk.\nPickup at noon.\nDepart at noon."
        edits = direct("Pages", "Bold the name in the sentence about silk. Reschedule pickup to dawn.", start)
        self.assertEqual([e.index for e in edits], [4, 9])
        edits = plan("Pages", "Switch the ring color to blue.", "Ring appears amber.", lambda *_: "Amber")
        self.assertEqual(edits[0].old, "amber")
        with self.assertRaises(Refusal):
            plan("Pages", "Switch the ring color to blue.", "Ring appears amber Amber.", lambda *_: "Amber")

    def test_no_unsafe_group(self):
        grid = "Unit\tCoach\tRent\nPort\tMoe\tLow\nGlen\tCam\tHigh"
        for query in ("Swap rents of Port and Glen then change both rents to Medium",
                      "Swap rents of Port and Glen then set all units to North",
                      "Set both coaches to Fred and set the Port coach to Ted",
                      "Swap rents of Port and Glen. Keep the rents unchanged. Set both coaches to Inez"):
            with self.assertRaises(Refusal):
                direct("Numbers", query, grid)
        for app, goal, original in (
            ("Numbers", "Set both rents to Small", grid + "\nBay\tJay\tLow"),
            ("Chrome", "Change air to hotel in the Bay bookmark", "Bay air\nAir Bay\nDeals"),
            ("Pages", "Move the lunch to noon", "Lunch at dawn.\nLunch at dusk."),
            ("Pages", "Bold the name in the sentence about lunch", "Joe and Kim serve lunch."),
            ("TextEdit", "Italicize tip on the line about carts", "Load carts. Do not tip or tip."),
            ("TextEdit", "Bold tip in the sentence about doors", "Open carts. View tip.")):
            with self.assertRaises(Refusal):
                direct(app, goal, original)

    def test_grader_rejects_shortcuts(self):
        target = {"after": "Tap bell. Tap gong.", "fonts": {"3": "Helvetica-Bold"}}
        ok = dict(original_fonts=["Plain"] * 4, after=target["after"], seconds=1, intact=True,
                  fonts=["Plain", "Plain", "Helvetica-Bold", "Plain"])
        self.assertTrue(compound_score(ok, target))
        for wrong in [dict(after="Tap bell. Tap bell."), dict(after="Tap gong. Tap bell."),
                      dict(fonts=ok["original_fonts"]), dict(intact=False), dict(seconds=30.01)]:
            self.assertFalse(compound_score({**ok, **wrong}, target))
        self.assertFalse(compound_score(ok, {**target, "refuse": True}))


if __name__ == "__main__":
    unittest.main()
