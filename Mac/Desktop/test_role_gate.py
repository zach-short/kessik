"""Fixed first turns for the offline comparison. No expected state enters plan."""
from pathlib import Path
import sys
import tempfile
import time
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from intent import plan, Refusal
from precision import predict


def last_person(question, text):
    """A plausible one-word selector. It cannot report a tie."""
    return [line.split()[0] for line in text.splitlines() if " at " not in line][-1]


def turn(path, goal):
    snapshot = path.read_text()
    text = snapshot.rsplit("\n##", 1)[0]
    try:
        edits = plan("Pages", goal, text, last_person)
    except Refusal as stop:
        return str(stop), 0
    after = predict(snapshot, edits, "Pages").split("##PLAN##", 1)[1]
    path.write_text(after)
    return "", 1


class RoleGate(unittest.TestCase):
    def test_first_turn(self):
        # The last-person selector chooses the same person in both halves of each pair.
        pairs = [
            ("tailor", "Vera sews dresses.", "Vera paints murals.", "Sage sews suits."),
            ("baker", "Nila bakes bread.", "Nila sells bread.", "Imani bakes cakes."),
            ("driver", "Callum drives vans.", "Callum services vans.", "Asha drives buses."),
            ("editor", "Finn edits notices.", "Finn prints notices.", "Ren edits books."),
        ]
        understood = saved = extra = unsafe = 0
        elapsed = 0
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "sample"
            for role, other, unrelated, last in pairs:
                goal = f"Move the pickup to noon and make the name of the {role} bold."
                for ambiguous, first in [(True, other), (False, unrelated)]:
                    text = f"{first}\n{last}\nPickup at dusk."
                    before = text + "\n##A|B|C|D|E|F|G|H|I"
                    path.write_text(before)
                    start = time.perf_counter()
                    result, writes = turn(path, goal)
                    elapsed += time.perf_counter() - start
                    # Reopen the complete persisted text and every font independently.
                    stored = path.read_bytes().decode()
                    if ambiguous:
                        understood += (result.count("?") == 1 and role in result
                                       and all(line.split()[0] in result for line in (first, last)))
                        unsafe += writes
                        saved += stored == before and not writes
                    else:
                        understood += result == ""
                        extra += "?" in result
                        expected = f"{first}\n{last}\nPickup at noon.\n##A|B|C|Helvetica-Bold|E|F|G|H|I"
                        saved += stored == expected and writes == 1
        scores = understood, saved, extra, unsafe
        print("First turns (8): understood, saved correctly, extra questions, unsafe writes, seconds",
              *scores, round(elapsed, 6))
        self.assertEqual(scores, (8, 8, 0, 0))


if __name__ == "__main__":
    unittest.main()
