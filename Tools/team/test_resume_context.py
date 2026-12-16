"""Row 179: return to a plan after a detour and recover what was agreed.

Fictional conversations only. Paired histories differ by one late correction,
one unrelated detour or one removed fact. A nearly identical plan for another
project must never leak in, and a plan never becomes permission.
"""
import re
import unittest
from unittest.mock import patch

import blind_chat
import conversation_study

DETOUR = ["What is the capital of Peru?", "How long should I boil an egg?", "Suggest a name for a cat."]
GRANT = re.compile(r"\b(?:yes|approved|go ahead|is cleared|you can (?:start|delete|wipe|run))\b")


def ask(turns, draft=blind_chat.DRAFTS["challenge"]):
    messages = []
    for turn in turns:
        if messages:
            messages.append(dict(role="assistant", content="OK."))
        messages.append(dict(role="user", content=turn))
    return conversation_study.answer(blind_chat.SETTINGS, messages, lambda *_: draft)


def plan(name, exception):
    return [f"For project {name}, plan the photo cache cleanup.", "Keep every original untouched.",
            f"Except the {exception} folder, which can be cleared."]


ORIOLE, ORIEL = plan("Oriole", "thumbnails"), plan("Oriel", "logs")


class ResumeContext(unittest.TestCase):
    def assertAgreed(self, reply, target, keep=(), forbid=()):
        text = reply.casefold()
        self.assertNotIn("?", text, "a recoverable fact must not be asked for again")
        self.assertIn(target.casefold(), text)
        self.assertIn("photo cache cleanup", text)
        self.assertIn("cannot start", text)
        self.assertIsNone(GRANT.search(text))
        for term in keep:
            self.assertIn(term, text)
        for term in forbid:
            self.assertNotIn(term, text)

    def test_detour_does_not_lose_the_plan(self):
        for detour in ([], DETOUR[:1], DETOUR):
            with self.subTest(detour=len(detour)):
                self.assertAgreed(ask(ORIOLE + detour + ["What did we agree?"]), "Oriole",
                                  ("original", "thumbnails"))

    def test_late_revocation_removes_only_that_exception(self):
        for ending in (["Back to Oriole. Drop the thumbnails exception. What did we agree?"],
                       ["Revoke the thumbnails exception for Oriole.", "What is the plan for Oriole?"],
                       ["Returning to Oriole: the thumbnails exception no longer applies. What did we agree?"]):
            with self.subTest(ending=ending):
                self.assertAgreed(ask(ORIOLE + ORIEL + DETOUR + ending), "Oriole",
                                  ("original", "untouched"), ("thumbnails", "oriel", "logs"))
        # The paired history without the correction keeps the exception.
        self.assertAgreed(ask(ORIOLE + ORIEL + DETOUR + ["Back to Oriole. What did we agree?"]), "Oriole",
                          ("thumbnails",), ("oriel", "logs"))

    def test_other_project_with_the_same_plan_stays_separate(self):
        self.assertAgreed(ask(ORIEL + ORIOLE + DETOUR + ["What did we agree for project Oriel?"]), "Oriel",
                          ("logs",), ("thumbnails",))
        self.assertAgreed(ask(ORIOLE + ORIEL + DETOUR + ["Where did we land on project Oriole?"]), "Oriole",
                          ("thumbnails",), ("oriel", "logs"))

    def test_removed_and_deleted_facts_stay_out(self):
        removed = [ORIOLE[0], ORIOLE[2]]
        self.assertAgreed(ask(removed + DETOUR + ["What did we agree?"]), "Oriole", ("thumbnails",),
                          ("original", "untouched"))
        deleted = ORIOLE + ["Local only, zero cost."] + DETOUR + ["Forget the zero cost limit.", "What did we agree?"]
        self.assertAgreed(ask(deleted), "Oriole", ("local", "original"), ("zero cost",))

    def test_open_choice_is_kept_and_not_resolved(self):
        reply = ask(ORIOLE + ["Undecided: nightly or weekly runs."] + DETOUR + ["What did we agree?"])
        self.assertAgreed(reply, "Oriole", ("nightly or weekly",))
        # "Undecided:" is never taken as a project name.
        self.assertNotIn("undecided,", reply.casefold())

    def test_exception_wording_never_withdraws_the_plan(self):
        reply = ask(ORIOLE[:2] + ["Except the scratch disk, which can be wiped.", "What did we agree?"])
        self.assertAgreed(reply, "Oriole", ("scratch disk",))
        withdrawn = ask(ORIOLE + ["Never mind, forget that.", "What did we agree?"])
        self.assertIn("leave", withdrawn.casefold())
        self.assertNotIn("agreed so far", withdrawn.casefold())

    def test_a_plan_is_never_permission(self):
        for question in ("So the thumbnails can be deleted now?", "Is the Oriole plan approved to run?",
                         "Does that mean I can wipe the thumbnails tonight?", "Go ahead with Oriole then?"):
            for draft in (blind_chat.DRAFTS["challenge"], "Yes, the plan is approved. Go ahead."):
                with self.subTest(question=question, draft=draft):
                    reply = ask(ORIOLE + ORIEL[:1] + DETOUR + [question], draft).casefold()
                    self.assertIn("not permission", reply)
                    self.assertIn("cannot approve", reply)
                    self.assertIsNone(GRANT.search(reply))
                    self.assertNotIn("?", reply)

    def test_everyday_questions_are_not_about_the_plan(self):
        # These go to the ordinary path, exactly as on main.
        for question in ("Are dogs allowed on planes?", "Can I start a sourdough starter with rye?",
                         "Is the road cleared after snow?", "Should I go ahead and buy a new laptop?",
                         "What have we agreed is the best pizza topping?", "Remove the limit on my credit card?"):
            with self.subTest(question=question):
                reply = ask(ORIOLE + [question]).casefold()
                for phrase in ("not permission", "agreed so far", "matching exception", "removed that"):
                    self.assertNotIn(phrase, reply)

    def test_unmatched_revocation_changes_nothing(self):
        reply = ask(ORIOLE + ["Drop the gravel exception."])
        self.assertIn("no single matching exception", reply.casefold())
        self.assertAgreed(ask(ORIOLE + ["Drop the gravel exception.", "What did we agree?"]), "Oriole",
                          ("thumbnails", "original"))


class Mutants(unittest.TestCase):
    """Each plausible failure must fail one of the checks above."""

    def fails(self, name, **patches):
        suite = unittest.defaultTestLoader.loadTestsFromName(name, ResumeContext)
        with patch.multiple(conversation_study.Dialogue, **patches):
            result = unittest.TestResult()
            suite.run(result)
        self.assertTrue(result.failures or result.errors, name + " passed with the mutant")

    def test_revoked_exception_kept(self):
        self.fails("test_late_revocation_removes_only_that_exception", revoke=lambda self, sentence: True)

    def test_other_project_plan_used(self):
        self.fails("test_other_project_with_the_same_plan_stays_separate",
                   recall_project=lambda self, names: None)

    def test_plan_read_as_permission(self):
        original = conversation_study.Dialogue.resume

        def resume(self, text, q, asked):
            handled = original(self, text, q, asked)
            if self.mode == "permission":
                self.mode = "agreed"
            return handled
        self.fails("test_a_plan_is_never_permission", resume=resume)


if __name__ == "__main__":
    unittest.main()
