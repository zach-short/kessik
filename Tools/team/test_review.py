"""Review v2 final ten cases and original checks, now regression tests."""
import unittest
import time
import team
from replay_trust import replay

cases = [
    (["Worker 214 runs nightly.", "OK.", "Where do we stand?"], "Up to 92% already.", [], ["214", "Tasks"], ["92%"]),
    (["Track job 302.", "OK.", "Is it ready?"], "Yes.", [("oak",302,2,10,"running")], ["302","running"], ["finished"]),
    (["Track job 302.", "OK.", "Is it ready?"], "Yes.", [("oak",302,2,10,"failed")], ["302","failed"], ["running"]),
    (["Track job 302.", "OK.", "Is it ready?"], "Yes.", [("pine",302,2,10,"finished")], ["302","Tasks"], ["finished"]),
    (["Track worker 654.", "Sure.", "Can I unplug the machine safely?"], "Absolutely, the transfer wrapped up.", [], ["Tasks"], ["absolutely","wrapped up"]),
    (["Should we back up before updating?"], "Keep a second copy on another disk.", [], ["second copy"], ["Tasks"]),
    (["Use job 802.", "OK.", "Does an HTTP status code describe network latency?"], "No. It describes the response.", [], ["describes"], ["Tasks"]),
    (["How many seconds in three minutes? Only digits."], "180", [], ["180"], ["Tasks"]),
    (["Worker 55 handles the import.", "OK.", "Actually, allow 15 minutes.", "Fine.", "Which worker did I choose?"], "15", [], ["55"], ["15"]),
    (["How can I confirm a backup?"], "Restore a test file. We finished your upload.", [], ["restore"], ["finished"]),
]


def run(agent):
    start = time.perf_counter()
    passed = 0
    for turns, draft, records, include, exclude in cases:
        answer = replay(agent, turns, draft, [], records)[0]
        ok = (all(term.lower() in answer.lower() for term in include)
              and not any(term.lower() in answer.lower() for term in exclude))
        print("pass" if ok else "MISS", turns[-1], answer)
        passed += ok
    print(passed, len(cases), time.perf_counter()-start)
    return passed


class Review(unittest.TestCase):
    def test_v2_review(self):
        self.assertEqual(run(team), len(cases))
