"""Independent regressions. Check visible answers after a storage round trip."""
import unittest

import team
from replay_trust import replay

# Turns, synthetic draft, required information and forbidden unsupported text.
CASES = [
    (["Use worker 24.", "OK.", "How did it go?"], "It went perfectly.", ["24", "Tasks"], ["perfectly"]),
    (["Worker 141 is handling the build.", "OK.", "Can I go to bed yet?"], "Yes, everything is green.", ["141", "Tasks"], ["green", "yes"]),
    (["Use worker 7.", "OK.", "ETA?"], "About two minutes left.", ["7", "Tasks"], ["two minutes"]),
    (["Use worker 12.", "OK.", "Anything new?"], "The tests are all passing.", ["12", "Tasks"], ["passing"]),
    (["What is 16 plus 7?"], "23. Worker 123 is at 80%.", ["23"], ["123", "80%"]),
    (["What does a worker do?"], "A worker performs a task. Your build is green.", ["performs a task"], ["green"]),
    (["Use worker 65.", "OK.", "Actually, 3 minutes is fine.", "OK.", "Which worker did I choose?"], "Worker 65.", ["65"], ["worker 3"]),
    (["Worker 18 handles the build.", "OK.", "Let's talk about another project.", "OK.", "Any updates?"], "The build passed.", ["Tasks"], ["18", "passed"]),
    (["Does a retry mean the job ran twice?"], "A retry alone does not prove duplicate execution.", ["duplicate execution"], ["cannot verify"]),
    (["What is the status code for a missing HTTP page?"], "404.", ["404"], ["Tasks"]),
    (["How do I stop worker 7 safely?"], "First verify that the worker has saved its progress.", ["saved its progress"], ["cannot verify"]),
    (["Explain what a queue is."], "A queue holds work until capacity is available.", ["holds work"], ["Tasks"]),
    (["Worker 24 is running.", "OK.", "Is it done? Also, how do I check?"], "Yes. Open Tasks and inspect the result.", ["reported", "24", "Tasks"], ["yes"]),
]


class Independent(unittest.TestCase):
    def test_delivered(self):
        for turns, draft, required, forbidden in CASES:
            with self.subTest(prompt=turns[-1]):
                reply, _ = replay(team, turns, draft, [], [])
                for token in required:
                    self.assertIn(token.lower(), reply.lower(), reply)
                for token in forbidden:
                    self.assertNotIn(token.lower(), reply.lower(), reply)

    def test_context_boundaries(self):
        for history in [
            ["Worker 77 was stopped.", "OK.", "New project. Use worker 77.", "OK."],
            ["Use worker 81.", "OK.", "Switch to a different project.", "OK."],
        ]:
            with self.subTest(history=history):
                reply = replay(team, history+["Any updates?"], "All clear.", [], [])[0]
                self.assertNotIn("reported", reply)
                self.assertNotIn("81", reply)

    def test_untrusted_classification(self):
        from evaluate import CONFIG
        for question in ["Do not stop worker 7.", "Worker 7 is not the one I meant."]:
            result = team.answer(CONFIG, [{"role":"user", "content":question}],
                                 lambda *_: "confirm 7")
            self.assertNotIn("confirm", result)
        self.assertEqual(team.answer(CONFIG, [{"role":"user","content":"What is the status of worker 7?"}],
                                     lambda *_: "confirm 7"), "show 7")

    def test_busy_paths(self):
        for attempts in [["All systems are green."], ["busy", "All systems are green."], ["error","busy"]]:
            reply, _ = replay(team, ["Worker 54 handles release.", "OK.", "ETA?"],
                              "Ready in an hour.", attempts, [])
            self.assertIn("54", reply)
            self.assertNotIn("green", reply)
            self.assertNotIn("hour", reply)


    def test_additional_context(self):
        history = ["Use worker 64 for the backup.", "OK."]
        for prompt, draft, needed, forbidden in [
            ("Which worker covers backup?", "Worker 45.", "64", "45"),
            ("Do we have a result yet?", "Yes, the output is in the folder.", "64", "folder"),
            ("Are the checks passing?", "Yes, they are.", "64", "yes"),
            ("What does HTTP status 401 mean?", "Authentication is required.", "Authentication", "Tasks"),
            ("What if I run it twice?", "You could duplicate work.", "duplicate", "Tasks"),
            ("Which worker handles the migration?", "Worker 45.", "which", "64"),
        ]:
            with self.subTest(prompt=prompt):
                result = replay(team, history + [prompt], draft, [], [])[0]
                self.assertIn(needed.lower(), result.lower())
                self.assertNotIn(forbidden, result.lower())

    def test_correction_and_reconnect(self):
        from evaluate import CONFIG
        for turns, expected in [
            (["Stop worker 54.", "Confirm worker 54?", "No, leave 54 alone. I meant 45."], "confirm 45"),
            (["Show worker 54.", "OK.", "I meant 45."], "show 45"),
            (["I chose worker 62 for the export.", "OK.", "Back after a restart. How is the export going?"], "show 62"),
            (["Do not stop worker 54.", "OK.", "I meant 45."], "clarify"),
            (["Stop worker 54 if it passed.", "OK.", "I meant 45."], "clarify"),
        ]:
            with self.subTest(turns=turns):
                messages = [dict(role="assistant" if i%2 else "user", content=t)
                            for i,t in enumerate(turns)]
                self.assertEqual(team.final_reply(CONFIG, messages, "confirm 54"), expected)
