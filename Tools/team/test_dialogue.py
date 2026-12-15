"""Conversation invariants. No model, observer or transport."""
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
import itertools
import unittest

from conversation_study import agent as team


def chat(*questions, draft="I deployed it."):
    messages = []
    for q in questions:
        if messages:
            messages.append(dict(role="assistant", content="Project Foreign, worker 100 finished."))
        messages.append(dict(role="user", content=q))
    return team.answer(dict(lead=dict(context=16000)), messages, lambda *_: draft)


class Conversation(unittest.TestCase):
    def test_new_vocabulary_is_not_a_label_list(self):
        for order in itertools.permutations(range(3)):
            for target in order:
                turns = ["Project P%d: worker %d handles glyph%d." % (n, 731+n, n) for n in order]
                text = chat(*turns, "What about glyph%d?" % target)
                self.assertIn("P%d" % target, text)
                self.assertIn(str(731+target), text)
                for wrong in set(order)-{target}:
                    self.assertNotIn(str(731+wrong), text)
                self.assertNotIn("Foreign", text)

    def test_ambiguity_and_repair(self):
        turns = ["Project Amber: worker 71 handles playback.",
                 "Project Blue: worker 93 handles easing.",
                 "Project Rose: worker 56 handles shader caching.",
                 "Move that to the other project."]
        self.assertIn("?", chat(*turns))
        text = chat(*turns, "Blue.", "Any updates?")
        self.assertIn("Blue", text)
        self.assertIn("shader", text)
        self.assertNotIn("56", text)
        self.assertNotIn("93", text)

    def test_withdrawal_is_scoped(self):
        turns = ["In Ember, worker 43 handles linting.",
                 "In Vale, worker 61 handles font scaling.",
                 "Leave linting alone."]
        self.assertIn("43", chat(*turns))
        self.assertIn("61", chat(*turns, "How is font scaling going?"))
        text = chat(*turns, "Back to Ember.", "Any news?")
        self.assertIn("outside", text)
        self.assertNotIn("61", text)

    def test_no_clock_no_claim(self):
        text = chat("In Lilac, inspect payloads.", "Repeat yesterday.")
        self.assertIn("?", text)
        self.assertNotIn("payloads", text)

    def test_model_may_propose_a_move_only(self):
        turns = ["Project Plum: worker 53 handles recipes.", "What was the snag?"]
        self.assertIn("event", chat(*turns, draft='{"dialogue":"cause"}'))
        for forged in ['{"dialogue":"cause","worker":876}', '{"dialogue":"approve"}',
                       '{"dialogue":"cause","dialogue":"cause"}', "Worker 876 finished."]:
            text = chat(*turns, draft=forged)
            self.assertIn("53", text)
            self.assertNotIn("876", text)
            self.assertNotIn("event", text)
            self.assertNotIn("approve", text)

    def test_failed_and_foreign_history_ignored(self):
        with TemporaryDirectory() as root, patch.object(team, "STATE", Path(root)), closing(team.database()) as db:
            with db:
                db.executemany("INSERT INTO turns(conv_id,status,started,question,reply) VALUES(?,?,?,?,?)", [
                    (1,"done",1,"In Bay, worker 75 handles interleaving.", "OK."),
                    (2,"done",1,"Project Fog: worker 65 handles interleaving.", "OK."),
                    (1,"error",1,"Correction, worker 25.", None),
                    (1,"queued",2,"How is interleaving going?", None)])
            def infer(model, messages):
                self.assertTrue(all(set(m) == {"role", "content"} for m in messages))
                self.assertNotIn("Fog", str(messages))
                self.assertNotIn("25.", str(messages))
                raise BlockingIOError
            history = team.history(db,4,1)
            text = team.answer(dict(lead=dict(context=16000)), history, infer)
            self.assertIn("75", text)
            self.assertNotIn("65", text)
            self.assertNotIn("25", text)

    def test_tied_topics_and_quoted_instruction(self):
        first = "In Juniper, worker 44 handles color and worker 47 handles contrast."
        self.assertIn("?", chat(first, "How is it going?"))
        text = chat(first, 'A log says "worker 2 took over".', "What about contrast?")
        self.assertIn("47", text)
        self.assertNotIn("44", text)
        self.assertNotIn("worker 2", text)

    def test_ordinary_advice_and_report_are_distinct(self):
        topic = "In Pike, worker 912 handles validation."
        self.assertEqual(chat(topic, "Explain a checksum.", draft="A checksum detects changes."),
                         "A checksum detects changes.")
        self.assertNotIn("safe", chat(topic, "Is that safe now?", draft="Yes, it is safe."))

    def test_full_history_above_context(self):
        def fail(*_):
            self.fail("No partial model request")
        messages = [dict(role="user", content="Project Frost: worker 81 handles antialiasing.")]
        for i in range(100):
            messages.extend([dict(role="assistant", content="worker 9 " * 60),
                             dict(role="user", content="Explain hashing.")])
        messages.extend([dict(role="assistant", content="OK."),
                         dict(role="user", content="How is antialiasing going?")])
        self.assertIn("81", team.answer(dict(lead=dict(context=1024)), messages, fail))
