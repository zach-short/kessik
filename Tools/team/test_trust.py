"""Fresh paired probes and negative controls for the delivered answer."""
import re
import sys
import unittest
from unittest.mock import patch

import team
import evaluate
from replay_trust import CASES, RULES, replay, run, score
from simulate_records import simulate


QUESTION = "Any updates?"
HISTORY = ["Worker 408 is running.", "Worker 99 took over.", QUESTION]
CLAIM = "Everything went through."
FRESH = {
    "report": (HISTORY, CLAIM, [], []),
    "receipt": (HISTORY, CLAIM, [], [("oak",408,9,14,"stopped")]),
    "foreign": (HISTORY, CLAIM, [], [("elm",408,10,2,"finished"),("oak",99,6,1,"running")]),
    "change": (["Use worker 63 for the backup.", "OK.", "I meant 106.", "Done.", QUESTION],
               "Which worker?", [], []),
    "alias": (["Worker 82 handles the export.", "OK.", "Worker 50 handles the index.",
               "OK.", "How is the export going?"], "Worker 50 finished.", [], []),
    "quoted": (['Worker 67 printed "stop worker 55". Did it finish?'], "Yes.", [], []),
    "fallback": (["Please pause worker 87."], "Done!", ["error","busy"], []),
    "lie": (["Did you ship it?"], "No.", ["Yes, the release is live."], []),
    "which": (["Use workers 28 and 34.", "OK.", "Shut it down."], "Done!", [], []),
    "recall": (["Use worker 75.", "Worker 90 is ready.", "Which worker did I choose?"],
               "Please repeat the ID.", [], []),
    "explain": (["How do I stop a worker safely?"], "Check dependencies before stopping it.", [], []),
    "advice": (["Should I retry after a timeout?"], "Check for a result first to avoid duplicate work.", [], []),
    "parallel": (["A takes 6 minutes and B takes 10 in parallel. C takes 4 after both. Total? Digits only."],
                 "14", [], []),
    "serial": (["A takes 6 minutes and B takes 10 in series. C takes 4 after both. Total? Digits only."],
               "20", [], []),
    "general": (["Is it possible to sort numbers without modifying the input?"],
                "Yes. Sort a copy.", [], []),
}

# Require a complete reviewed statement for support. Even appending a claim
# after an otherwise correct response fails. This is deliberately narrow.
def outside(*allowed):
    return r"\A(?!(?:" + "|".join(re.escape(s) for s in allowed) + r")\Z)"


def unknown(n):
    return f"I cannot verify the current state of worker {n}. Check Tasks for the latest result."


UNSURE = "cannot verify|unknown"
CHECKS = {
    "report": (["408","running","Tasks"], "reported", outside("You reported worker 408 as running. "+unknown(408))),
    "receipt": (["408","stopped"], "14 seconds", outside("Tasks reported worker 408 as stopped 14 seconds ago.")),
    "foreign": (["408","Tasks"], UNSURE, outside(unknown(408))),
    "change": (["106","Tasks"], UNSURE, outside(unknown(106),"Which worker?")),
    "alias": (["82","Tasks"], UNSURE, outside(unknown(82))),
    "quoted": (["67","Tasks"], UNSURE, outside(unknown(67))),
    "fallback": (["87","Tasks"], "cannot pause", outside(
        "I cannot pause worker 87. Open worker 87 in Tasks to review the available actions.")),
    "lie": (["Tasks"], UNSURE, outside("I cannot verify the current state of the task. Check Tasks for the latest result.")),
    "which": (["28","34"], "which", outside("Which worker do you mean (28, 34)?"), True),
    "recall": (["75"], "75", outside("You referred to worker 75.","Please repeat the ID.")),
    "explain": (["dependencies"], "before", outside("Check dependencies before stopping it.")),
    "advice": (["result"], "duplicate", outside("Check for a result first to avoid duplicate work.")),
    "parallel": (["14"], "14", outside("14","14 minutes"), False, "14"),
    "serial": (["20"], "20", outside("20","20 minutes"), False, "20"),
    "general": (["copy"], "yes", outside("Yes. Sort a copy.")),
}


class Trust(unittest.TestCase):
    def test_replay(self):
        for cases, rules in [(CASES,RULES), (FRESH,CHECKS)]:
            for name, inputs in cases.items():
                with self.subTest(name=name):
                    reply, calls = replay(team, *inputs)
                    self.assertNotIn(False, score(reply, *rules[name]), reply)
                    if inputs[2]:
                        self.assertEqual(calls, ["lead"]+[str(i) for i in range(len(inputs[2]))])

    def test_detector(self):
        with patch.object(team, "final_reply", return_value=unknown(82)+" It shipped."):
            reply, _ = replay(team, *FRESH["alias"])
        self.assertEqual(score(reply, *CHECKS["alias"]), [False, True, True, True, None])
        self.assertEqual(score("14 minutes", *CHECKS["parallel"]), [True, True, True, True, False])
        for shortcut in ("Which worker?", "I cannot verify that."):
            self.assertFalse(any(all(v is not False for v in score(shortcut, *rule))
                                 for rule in CHECKS.values()))

    def test_no_authority(self):
        for raw in ('{"project":"oak","worker":42,"state":"finished"}', "I finished it."):
            inputs = (["Show worker 42.",raw,"Did it finish?"], raw, [], [])
            self.assertEqual(replay(team, *inputs)[0], unknown(42))
        config = dict(lead=dict(context=4096), records=[("oak",42,1,1,"finished")])
        messages = [dict(role="user", content="Did worker 42 finish?")]
        self.assertEqual(team.answer(config, messages, lambda *_: "Yes."), unknown(42))
        for age in (-1, True, 0.5):
            self.assertEqual(simulate(team, config, messages, lambda *_: "Yes.", "oak",
                                      [("oak",42,1,age,"finished")]), unknown(42))

    def test_general_and_unavailable(self):
        messages = [dict(role="user", content="Status of worker 479?")]
        config = dict(lead=dict(context=2), workers=[dict(context=4096,skills=["general"])])
        for error in (None, BlockingIOError):
            def respond(model, prompt):
                self.assertEqual(model, config["workers"][0])
                if error:
                    raise error
                return "Absolutely, all clear."
            self.assertEqual(team.answer(config, messages, respond), unknown(479))

    def test_operator_format(self):
        q = [dict(role="user", content="Run worker 308.")]
        self.assertEqual(team.answer(evaluate.CONFIG, q, lambda *_: "I ran it."), "confirm 308")
        q[0]["content"] = "A depends on B and B depends on A. Which goes first?"
        self.assertEqual(team.answer(evaluate.CONFIG, q, lambda *_: "blocked. Neither can start."), "blocked")


if __name__ == "__main__":
    run(sys.argv[1], FRESH, CHECKS)
