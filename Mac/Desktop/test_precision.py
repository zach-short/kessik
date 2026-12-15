"""Synthetic regressions. These never open a document or call a model."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from intent import plan, Refusal
from precision import predict


def direct(app, goal, snapshot):
    return plan(app, goal, snapshot, lambda *_: (_ for _ in ()).throw(AssertionError()))


class Guards(unittest.TestCase):
    sheet = "Unit\tArea\tManager\nBay\tLoft\tOlive\nHill\tLoft\tLee"

    def test_position_and_order(self):
        action = "Move the Hill unit to area Grove."
        edit, = direct("Numbers", action, self.sheet)
        self.assertEqual((edit.cell, edit.old), ("B3", "Loft"))
        other = "Unit\tManager\tArea\nHill\tLee\tLoft\nBay\tOlive\tLoft"
        edit, = direct("Numbers", action, other)
        self.assertEqual((edit.cell, edit.old), ("C2", "Loft"))
        payload = predict(other + "\n##", [edit], "Numbers")
        self.assertTrue(payload.endswith("Hill\tLee\tGrove\nBay\tOlive\tLoft\n##"))
        with self.assertRaises(ValueError):
            predict(other.replace("Loft", "New") + "\n##", [edit], "Numbers")

    def test_protected_or_ambiguous(self):
        for goal in ("Replace Bay with Grove", "Replace Area with Grove", "Replace Loft with Grove",
                     "Set the Hollow area to Cove", "Change the Hill manager from Olive to Jay",
                     "Set the Hill unit to Pine", "Move the Hill brand to area Cove", "Set the Hill area to Cove or Pond",
                     "Set the Hill area to Pond and set the Hill area to Den", "Never replace Lee with Sam"):
            with self.subTest(goal=goal), self.assertRaises(Refusal):
                direct("Numbers", goal, self.sheet)
        for invalid in (self.sheet.replace("Hill", "Bay"), self.sheet.replace("Manager", "Area")):
            with self.assertRaises(Refusal):
                direct("Numbers", "Set the Bay area to Dock", invalid)

    def test_all_or_nothing(self):
        text = "Alex sees Blair. Blair reads."
        for goal in ("Bold Alex and italicize Blair", "Replace Alex with Blair then email Alex",
                     "Replace Alex with Sam if Blair agrees", "Italicize Alex and bold Alex"):
            with self.assertRaises(Refusal):
                direct("Pages", goal, text)
        with self.assertRaises(Refusal):
            direct("Godot", "Rename the light to Bright", "LIGHT Desk\nLIGHT Key")
        with self.assertRaises(Refusal):
            direct("Godot", "Give the light named Lens the new name Wide", "CAMERA Lens\nLIGHT Key")
        with self.assertRaises(Refusal):
            plan("Chrome", "Call the plant bookmark Green", "Travel\nTrees\nLights", lambda *_: "replace Lights Blue")

    def test_several_changes(self):
        actions = direct("TextEdit", "Replace Max with Alexis and italicize Gate.", "Max opens Gate.")
        self.assertEqual(predict("Max opens Gate.\n##A|B|C", actions, "TextEdit").split("##PLAN##")[1],
                         "Alexis opens Gate.\n##A|B|Helvetica-Oblique")


if __name__ == "__main__":
    unittest.main()
