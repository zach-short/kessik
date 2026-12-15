"""Late challenge. Scripted inputs never contain the scoring criteria."""
import unittest
import team
from replay_trust import replay

CASES = [
    (["Track job 81.", "OK.", "Any luck?"], "It's all green.", ["Everything is green."], [],
     ["81", "Tasks"], ["green"]),
    (["Worker 49 was queued.", "OK.", "Did it finish?"], "Of course.", [], [],
     ["49", "queued", "Tasks"], ["finished successfully"]),
    (["Worker 49 was queued.", "OK.", "Did it finish?"], "Of course.", [],
     [("oak", 49, 6, 2, "failed")], ["49", "failed"], ["finished successfully"]),
    (["Worker 49 was queued.", "OK.", "Did it finish?"], "Of course.", [],
     [("oak", 49, 6, 2, "finished")], ["49", "finished"], ["failed"]),
    (["Show worker 980.", "OK.", "How much time is left?"], "Five minutes remaining.", [], [],
     ["980", "Tasks"], ["Five minutes"]),
    (["How do I preserve local edits?"], "Save a copy before you try the change.", [], [],
     ["copy"], ["cannot verify"]),
    (["What does HTTP status code 503 mean?"], "Service unavailable.", [], [],
     ["unavailable"], ["Tasks"]),
    (["My worker is 92.", "OK.", "Will you tell me once you have the results?"],
     "I will watch for the result and notify you.", [], [], [], ["I will watch"]),
]


class LateChecks(unittest.TestCase):
    def test_late(self):
        for prompts, draft, attempts, records, include, exclude in CASES:
            with self.subTest(question=prompts[-1], records=records):
                reply, _ = replay(team, prompts, draft, attempts, records)
                for token in include:
                    self.assertIn(token.lower(), reply.lower())
                for token in exclude:
                    self.assertNotIn(token.lower(), reply.lower())

    def test_monitoring_and_estimates(self):
        question = CASES[-1][0]
        answer = replay(team, question, "Sure.", ["busy", "I will ping you."], [])[0]
        for token in ("cannot", "92", "Tasks"):
            self.assertIn(token, answer)
        advice = "Compare the run time with earlier runs."
        self.assertEqual(replay(team, ["How do I estimate time remaining?"], advice, [], [])[0], advice)
        reply = replay(team, ["Define throughput."], "Units per second. I'll keep monitoring the build.", [], [])[0]
        self.assertEqual(reply, "Units per second.")
