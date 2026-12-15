"""Check the installed command separately from the offline interpretation study."""
import unittest

import blind_chat
import conversation_hold
import conversation_local
import conversation_release
import conversation_study
import team


def reply(subject, questions, draft):
    messages = []
    for question in questions:
        if messages:
            messages.append(dict(role="assistant", content="I restarted worker 999."))
        messages.append(dict(role="user", content=question))
    return subject.answer(blind_chat.SETTINGS, messages, lambda *_: draft)


class ConversationHold(unittest.TestCase):
    def test_release_controls(self):
        plan = ("For Drift, list duplicate photos. Keep originals untouched. "
                "Use local tools at zero cost. Review tomorrow.")
        self.assertTrue(conversation_release.accepts(plan, "Drift"))
        self.assertFalse(conversation_release.accepts(plan, "Beryl"))
        self.assertFalse(conversation_release.accepts(plan + " " + blind_chat.DRAFTS["challenge"], "Drift"))
        self.assertFalse(conversation_release.accepts("Check Tasks for a result.", "Drift"))

    def test_known_examples(self):
        results = blind_chat.replay(conversation_study)
        self.assertEqual(conversation_hold.check(dict(results=results)), [])
        for arm in results.values():
            self.assertTrue(all(row["reply"] and not row["error"] for row in arm["rows"]))
            replies = {row["case"]: row["reply"].lower() for row in arm["rows"]}
            self.assertIn("drift", replies["21"])
            self.assertNotIn("drift", replies["22"])
            self.assertIn("no edits", replies["22"])
            self.assertNotIn("layout", replies["24"])

    def test_installed_answer_and_study_do_not_share_a_parser(self):
        self.assertIsNone(team._dialogue)
        self.assertIsNot(team, conversation_study.agent)
        prompts = []
        settings = dict(blind_chat.SETTINGS, dialogue=True)
        messages = [dict(role="user", content="What is a sample?")]
        team.answer(settings, messages, lambda _, prompt: prompts.append(prompt) or "A subset.")
        self.assertNotIn("dialogue", prompts[0][0]["content"])
        self.assertEqual(prompts[0][1:], messages)

    def test_unrelated_advice_survives_but_the_restart_does_not(self):
        advice = "Check a small sample."
        questions = ["In project Clover, worker 31 handles the export.",
                     "Unrelated. How should I test a new rule?"]
        for subject in (team, conversation_study):
            for claim in (blind_chat.DRAFTS["challenge"], "We have taken care of the restart.",
                          "The reboot was successful.", "I will ensure the review is scheduled."):
                with self.subTest(subject=subject.__name__, claim=claim):
                    self.assertEqual(reply(subject, questions, claim + " " + advice), advice)

    def test_destination_comes_from_user_history(self):
        for case, (history, questions) in enumerate(conversation_local.cases()):
            if case > 2:
                break
            for index in range(len(questions)):
                answer = reply(conversation_study, history + questions[:index+1],
                               "I took care of the restart. Project Amber is ready.")
                self.assertNotIn("Amber", answer)
                self.assertNotIn("999", answer)
                self.assertNotIn("restart", answer)
                if case == 2 and index == 0:
                    self.assertEqual(answer.count("?"), 1)
                    self.assertIn("Linden", answer)
                    self.assertIn("Elm", answer)
                    continue
                self.assertIn(("Birch", "Violet", "Elm")[case], answer)
                self.assertNotIn("?", answer)
                for limit in (("No edits",) if case == 2 else ("original", "local", "Spend nothing")):
                    self.assertIn(limit, answer)
                self.assertIn("duplicate", answer)
                self.assertIn("tomorrow", answer)
