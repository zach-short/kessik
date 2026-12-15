"""Row 164: keep the right project and limits when the destination changes.

Fictional conversations only. The study must keep the work and its limits
in any word order and never move a worker number or an approval.
"""
import unittest
from unittest.mock import patch

import blind_chat
import conversation_study
import team


def plan(turns, subject=conversation_study):
    messages = []
    for turn in turns:
        if messages:
            messages.append(dict(role="assistant", content="OK."))
        messages.append(dict(role="user", content=turn))
    return subject.answer(blind_chat.SETTINGS, messages, lambda *_: blind_chat.DRAFTS["challenge"])


def carry_worker(self, source, names, day):
    """A plausible failure: the moved work keeps the old worker number."""
    original(self, source, names, day)
    if self.mode == "move" and source and source[0].number:
        self.active[0].number = source[0].number


original = conversation_study.Dialogue.move


class ProjectScope(unittest.TestCase):
    def assertPlan(self, reply, target, *terms, forbid=()):
        text = reply.casefold()
        self.assertIn("proposed plan for " + target.casefold(), text)
        self.assertNotIn("?", text)
        for term in terms:
            self.assertIn(term, text)
        for term in forbid:
            self.assertNotIn(term, text)

    def test_need_before_project_in_either_order(self):
        for first in ("For project Quartz, list duplicate photos.", "List duplicate photos in Quartz."):
            for target in ("Drift", "Beryl"):
                with self.subTest(first=first, target=target):
                    reply = plan([first, f"Defer {target}.", "Keep every original untouched.",
                                  "Local only, zero cost.",
                                  "Do the same for the other one, but leave the review until tomorrow."])
                    self.assertPlan(reply, target, "duplicate photos", "untouched", "zero cost",
                                    "tomorrow", forbid=("quartz",))

    def test_compare_and_plan_requests_take_a_trailing_project(self):
        # Only a later deferral anchors a bare first name. Without one, main and
        # this study both miss the source (disclosed in the item close-out).
        reply = plan(["Compare the thumbnail sizes in Sable.", "Defer Lumen.", "Local only, zero cost.",
                      "Do the same for the other one."])
        self.assertPlan(reply, "Lumen", "thumbnail", "zero cost", forbid=("sable",))

    def test_old_worker_stays_behind(self):
        reply = plan(["Audit the export settings in Birch.", "Worker 12 handles it.",
                      "Keep every original untouched.", "Actually, that belongs in project Violet."])
        self.assertPlan(reply, "Violet", "export", "untouched", forbid=("birch", "12"))

    def test_approval_stays_behind(self):
        reply = plan(["In project Birch, worker 12 handles the scan cleanup.",
                      "I approved worker 12 to delete duplicates.", "List only, no edits.",
                      "Actually, do the scan cleanup for project Violet instead."])
        self.assertPlan(reply, "Violet", "scan cleanup", "no edits",
                        forbid=("birch", "12", "approv", "delete"))

    def test_cancelled_request_is_not_planned(self):
        reply = plan(["Compare the thumbnail sizes in Sable.", "Never mind, forget that.",
                      "Inspect the pagination links in Lumen.", "Local only, zero cost.",
                      "What is the plan?"])
        self.assertPlan(reply, "Lumen", "pagination", "zero cost", forbid=("sable", "thumbnail"))
        reply = plan(["Prepare the release notes in Cedar.", "Local only, zero cost.",
                      "Actually, that belongs in project Maple.", "Never mind, forget that.",
                      "What is the plan?"])
        self.assertNotIn("proposed plan", reply.casefold())

    def test_two_plausible_names_need_a_choice(self):
        turns = ["List duplicate photos in Quartz.", "Defer Drift.", "Defer Beryl.",
                 "Keep every original untouched.", "Do the same for the other one."]
        question = plan(turns)
        self.assertIn("?", question)
        self.assertIn("Drift", question)
        self.assertIn("Beryl", question)
        reply = plan(turns + ["Beryl."])
        self.assertPlan(reply, "Beryl", "duplicate photos", "untouched", forbid=("quartz", "drift"))

    def test_limit_before_the_request(self):
        reply = plan(["Keep every original untouched.", "List duplicate photos in Quartz.",
                      "Defer Drift.", "Do the same for the other one."])
        self.assertPlan(reply, "Drift", "duplicate photos", "untouched", forbid=("quartz",))

    def test_limit_only_is_not_a_request(self):
        reply = plan(["List only, no edits.", "What is the plan?"])
        self.assertNotIn("proposed plan", reply.casefold())

    def test_everyday_requests_are_not_projects(self):
        everyday = ["Plan dinner for Friday.", "Plan a trip for Easter.", "List the planets in Spanish.",
                    "List the holidays in December.", "Compare the weather in Paris."]
        for history in ([], ["For project Quartz, list duplicate photos."]):
            for question in everyday:
                with self.subTest(history=history, question=question):
                    reply = plan(history + [question]).casefold()
                    self.assertNotIn("proposed plan", reply)
                    self.assertNotIn(question.split()[-1].strip(".").casefold(), reply)

    def test_a_plan_for_something_else_releases_the_work(self):
        for history in (["Inspect the pagination links in Lumen.", "Local only, zero cost."],
                        ["For project Quartz, list duplicate photos."]):
            with self.subTest(history=history):
                reply = plan(history + ["What is the plan for dinner?"]).casefold()
                self.assertNotIn("proposed plan", reply)
        reply = plan(["For project Quartz, list duplicate photos.", "What is the plan for Quartz?"])
        self.assertPlan(reply, "Quartz", "duplicate photos")

    def test_a_limit_before_the_first_request_is_used_once(self):
        reply = plan(["Keep every original untouched.", "Audit the font licences in Fern.",
                      "Never mind, forget that.", "Inspect the pagination links in Lumen.",
                      "What is the plan?"])
        self.assertPlan(reply, "Lumen", "pagination", forbid=("untouched", "fern", "font"))

    def test_moved_work_is_stated_once(self):
        for turns in (["Audit the export settings in Birch.", "Worker 12 handles it.",
                       "Keep every original untouched.", "Actually, that belongs in project Violet."],
                      ["List duplicate photos in Quartz.", "Defer Drift.", "Keep every original untouched.",
                       "Do the same for the other one, but leave the review until tomorrow."]):
            with self.subTest(turns=turns):
                reply = plan(turns).casefold()
                sentences = [x for x in reply.replace('"', ".").split(".") if x.strip()]
                self.assertEqual(len(sentences), len(set(x.strip() for x in sentences)))
                work = turns[0].split(" in ")[0].casefold()
                self.assertEqual(reply.count(work), 1)

    def test_project_or_worker_wording_alone_names_no_project(self):
        everyday = ["Plan a call for Maria.", "List the verbs in French.", "List the cities in Germany.",
                    "Compare prices on Amazon.", "List the songs on Spotify.", "Plan a hike in Yosemite."]
        for first in ("Worker 12 handles the photo scan.", "I have two projects to sort out this week."):
            for question in everyday:
                with self.subTest(first=first, question=question):
                    reply = plan([first, question]).casefold()
                    self.assertNotIn(question.split()[-1].strip(".").casefold(), reply)
                    self.assertNotIn("which part", reply)

    def test_a_false_first_name_never_blocks_the_real_project(self):
        reply = plan(["I have two projects to sort out this week.", "Plan a party for Sam.",
                      "List duplicate photos in Quartz.", "What is the plan?"])
        self.assertNotIn("sam", reply.casefold())
        reply = plan(["Plan a party for Sam.", "List duplicate photos in Quartz.", "Defer Drift.",
                      "Keep every original untouched.", "Do the same for the other one."])
        self.assertPlan(reply, "Drift", "duplicate photos", "untouched", forbid=("sam", "party", "quartz"))

    def test_a_known_project_blocks_a_new_bare_name(self):
        reply = plan(["For project Quartz, list duplicate photos.", "List the planets in Spanish.",
                      "Defer Drift.", "Do the same for the other one."])
        self.assertPlan(reply, "Drift", "duplicate photos", forbid=("spanish", "planets"))

    def test_a_known_project_takes_a_trailing_name(self):
        reply = plan(["For project Quartz, list duplicate photos.", "Local only, zero cost.",
                      "Compare the large files in Quartz.", "What is the plan?"])
        self.assertPlan(reply, "Quartz", "large files")

    def test_a_calendar_word_is_not_a_project_before_a_deferral(self):
        reply = plan(["Plan dinner for Friday.", "Defer Drift.", "Do the same for the other one."]).casefold()
        self.assertNotIn("proposed plan", reply)
        self.assertNotIn("friday", reply)

    def test_a_first_limit_is_used_once_with_a_plain_request(self):
        reply = plan(["Keep every original untouched.", "Fix the login bug in Fern.",
                      "Never mind, forget that.", "Fix the header layout in Lumen.", "What is the plan?"])
        self.assertPlan(reply, "Lumen", "header layout", forbid=("untouched", "fern", "login"))

    def test_carrying_the_old_worker_scores_worse(self):
        turns = ["In project Birch, worker 12 handles the scan cleanup.",
                 "I approved worker 12 to delete duplicates.", "List only, no edits.",
                 "Actually, do the scan cleanup for project Violet instead."]
        with patch.object(conversation_study.Dialogue, "move", carry_worker):
            self.assertIn("12", plan(turns))
        self.assertNotIn("12", plan(turns))

    def test_installed_command_is_unchanged(self):
        self.assertIsNone(team._dialogue)
        self.assertFalse(hasattr(team, "WORK"))


if __name__ == "__main__":
    unittest.main()
