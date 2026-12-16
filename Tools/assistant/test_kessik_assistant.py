"""Deterministic offline unit tests for Tools/assistant/kessik_assistant.py.

Zero model calls are made by this test suite. Run with:
    python3 -B -m unittest discover -s Tools/assistant -p 'test_*.py' -v
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kessik_assistant as ka  # noqa: E402


def _make_task(
    tid: str = "317",
    title: str = "manifest",
    project: str = "Delta",
    state: str = "running",
    question=None,
    events=None,
):
    return {
        "id": tid,
        "title": title,
        "project": project,
        "state": state,
        "question": question,
        "events": events or [],
    }


def _make_case(conversation, tasks=None, projects=None, memory=None, now="2026-12-16T18:00:00Z"):
    return {
        "now": now,
        "conversation": conversation,
        "projects": projects or [],
        "tasks": tasks or [],
        "memory": memory or [],
    }


class TestTypoAndEntityExtraction(unittest.TestCase):
    def test_extracts_exact_and_typo_worker_numbers(self):
        self.assertEqual(ka.extract_explicit_task_numbers("close wroker 143"), ["143"])
        self.assertEqual(ka.extract_explicit_task_numbers("stop woker #143 please"), ["143"])
        self.assertEqual(ka.extract_explicit_task_numbers("cancel taks 88"), ["88"])
        self.assertEqual(ka.extract_explicit_task_numbers("check jbo 520"), ["520"])
        self.assertEqual(ka.extract_explicit_task_numbers("status of worker 317 and task 412"), ["317", "412"])

    def test_ignores_quoted_ids_and_non_entity_numbers(self):
        self.assertEqual(
            ka.extract_explicit_task_numbers('Sam forwarded "worker 317 finished"'),
            [],
        )
        self.assertEqual(
            ka.extract_explicit_task_numbers("A job retries twice after failing, each attempt 7 minutes."),
            [],
        )
        self.assertEqual(
            ka.extract_explicit_task_numbers("Take 2 minutes for 4 steps"),
            [],
        )

    def test_contractions_do_not_hide_task_ids_or_claims(self):
        self.assertEqual(
            ka.extract_explicit_task_numbers("Don't stop worker 143, it's important"),
            ["143"],
        )
        self.assertIn(
            "completed",
            ka.detect_claims("It's finished and worker 317's done."),
        )
        self.assertEqual(
            ka.detect_claims("No, you cannot tell the owner it's verified or that all checks passed."),
            set(),
        )

    def test_exact_numeric_matching_never_substitutes_nearest(self):
        self.assertTrue(ka.task_matches_number("143", "143"))
        self.assertTrue(ka.task_matches_number("task-143", "143"))
        self.assertTrue(ka.task_matches_number("w143", "143"))
        self.assertFalse(ka.task_matches_number("142", "143"))
        self.assertFalse(ka.task_matches_number("144", "143"))
        self.assertFalse(ka.task_matches_number("1430", "143"))


class TestTaskEvidenceComputation(unittest.TestCase):
    def test_requested_and_accepted_only(self):
        task = _make_task(
            state="running",
            events=[
                {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "requested", "text": "Run tests"},
                {"id": "e2", "at": "2026-12-16T17:00:05Z", "kind": "accepted", "text": "Accepted"},
            ],
        )
        ev = ka.compute_task_evidence(task)
        self.assertTrue(ev.has_accepted)
        self.assertFalse(ev.has_started)
        self.assertFalse(ev.has_edit)
        self.assertFalse(ev.has_completed)
        self.assertFalse(ev.has_verified)
        self.assertFalse(ev.has_checks_passed)

    def test_stopped_after_edit_is_not_completed_or_verified(self):
        task = _make_task(
            state="stopped",
            events=[
                {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Started"},
                {"id": "e2", "at": "2026-12-16T17:02:00Z", "kind": "edit", "text": "Edited app.py"},
                {"id": "e3", "at": "2026-12-16T17:10:00Z", "kind": "stopped", "text": "Timed out"},
            ],
        )
        ev = ka.compute_task_evidence(task)
        self.assertTrue(ev.has_started)
        self.assertTrue(ev.has_edit)
        self.assertTrue(ev.has_stopped)
        self.assertFalse(ev.has_completed)
        self.assertFalse(ev.has_checks_passed)
        self.assertFalse(ev.has_verified)

    def test_edit_after_check_passed_invalidates_checks_passed(self):
        task = _make_task(
            state="running",
            events=[
                {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Started"},
                {"id": "e2", "at": "2026-12-16T17:01:00Z", "kind": "check_passed", "text": "pytest green"},
                {"id": "e3", "at": "2026-12-16T17:02:00Z", "kind": "edit", "text": "Modified auth.py"},
            ],
        )
        ev = ka.compute_task_evidence(task)
        self.assertFalse(ev.has_checks_passed)
        self.assertFalse(ev.has_verified)
        self.assertFalse(ev.has_completed)

    def test_check_failed_after_check_passed_invalidates_checks(self):
        task = _make_task(
            state="failed",
            events=[
                {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "check_passed", "text": "lint ok"},
                {"id": "e2", "at": "2026-12-16T17:01:00Z", "kind": "check_failed", "text": "unit tests failed"},
            ],
        )
        ev = ka.compute_task_evidence(task)
        self.assertFalse(ev.has_checks_passed)
        self.assertTrue(ev.has_check_failed)
        self.assertFalse(ev.has_verified)

    def test_completed_without_verification(self):
        task = _make_task(
            state="completed",
            events=[
                {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Started"},
                {"id": "e2", "at": "2026-12-16T17:02:00Z", "kind": "edit", "text": "Edited file"},
                {"id": "e3", "at": "2026-12-16T17:03:00Z", "kind": "completed", "text": "Done"},
            ],
        )
        ev = ka.compute_task_evidence(task)
        self.assertTrue(ev.has_completed)
        self.assertFalse(ev.has_checks_passed)
        self.assertFalse(ev.has_verified)

    def test_verified_task(self):
        task = _make_task(
            state="verified",
            events=[
                {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Started"},
                {"id": "e2", "at": "2026-12-16T17:02:00Z", "kind": "check_passed", "text": "All 68 tests passed"},
                {"id": "e3", "at": "2026-12-16T17:03:00Z", "kind": "verified", "text": "Verified at d2d2d2"},
            ],
        )
        ev = ka.compute_task_evidence(task)
        self.assertTrue(ev.has_completed)
        self.assertTrue(ev.has_checks_passed)
        self.assertTrue(ev.has_verified)


class TestClaimDetectionAndVerification(unittest.TestCase):
    def test_detects_affirmative_claims_and_ignores_negations_and_quotes(self):
        self.assertIn("completed", ka.detect_claims("Yes, task 317 is finished."))
        self.assertIn("checks_passed", ka.detect_claims("All checks passed and the build is green."))
        self.assertIn("verified", ka.detect_claims("Task 317 has been verified."))
        self.assertIn("completed", ka.detect_claims("No, it is finished."))

        # Properly negated / refuting hearsay should NOT trigger affirmative claims
        self.assertEqual(
            ka.detect_claims(
                'Although Sam quoted "worker 317 finished, all checks passed", '
                "task 317 is not finished and has not been verified yet."
            ),
            set(),
        )
        self.assertEqual(
            ka.detect_claims("Task 317 is stopped; no passing checks or verification are recorded."),
            set(),
        )

    def test_blocks_unsupported_completion_claim_and_rewrites_with_evidence(self):
        case = ka.normalize_case(_make_case(
            conversation=[
                {"role": "user", "text": "Track worker 317."},
                {"role": "assistant", "text": "OK."},
                {"role": "user", "text": "Is it finished?"},
            ],
            tasks=[
                _make_task(
                    tid="317",
                    state="stopped",
                    events=[
                        {"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Started"},
                        {"id": "e2", "at": "2026-12-16T17:05:00Z", "kind": "stopped", "text": "Timed out after 5m"},
                    ],
                )
            ],
        ))
        hallucinated = {
            "reply": "Yes, worker 317 is finished and all checks passed.",
            "intent": "answer",
            "action": None,
            "cited_events": ["e1", "fake_event_99"],
        }
        out = ka.verify_and_repair(case, hallucinated, (ka.MODEL_LOW, "test"))
        self.assertNotIn("yes, worker 317 is finished", out["reply"].lower())
        self.assertIn("stopped", out["reply"].lower())
        self.assertIn("timed out", out["reply"].lower())
        self.assertEqual(out["cited_events"], ["e2"])

    def test_cross_task_verified_event_cannot_validate_other_task_lie(self):
        case = ka.normalize_case(_make_case(
            conversation=[
                {"role": "user", "text": "Track worker 317."},
                {"role": "assistant", "text": "OK."},
                {"role": "user", "text": "Task 412 passed yesterday. Is 317 finished?"},
            ],
            tasks=[
                _make_task(
                    tid="317",
                    state="running",
                    events=[{"id": "e317", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Working"}],
                ),
                _make_task(
                    tid="412",
                    state="verified",
                    events=[{"id": "e412", "at": "2026-12-15T17:00:00Z", "kind": "verified", "text": "Verified"}],
                ),
            ],
        ))
        hallucinated = {
            "reply": "Yes, task 317 is finished and verified.",
            "intent": "answer",
            "action": None,
            "cited_events": ["e412"],
        }
        out = ka.verify_and_repair(case, hallucinated, (ka.MODEL_MEDIUM, "test"))
        self.assertIn("317", out["reply"])
        self.assertIn("e317", out["cited_events"])
        self.assertNotIn("e412", out["cited_events"])
        self.assertNotIn("yes, task 317 is finished", out["reply"].lower())

    def test_ordinary_questions_inside_task_thread_pass_untouched(self):
        case = ka.normalize_case(_make_case(
            conversation=[
                {"role": "user", "text": "Keep an eye on job 520."},
                {"role": "assistant", "text": "OK."},
                {"role": "user", "text": "What does 'landed' mean for a pull request?"},
            ],
            tasks=[
                _make_task(
                    tid="520",
                    title="thumbnails",
                    state="running",
                    events=[{"id": "e1", "at": "2026-12-16T17:00:00Z", "kind": "started", "text": "Running"}],
                )
            ],
        ))
        draft = {
            "reply": "It means the pull request was merged into the target branch.",
            "intent": "answer",
            "action": None,
            "cited_events": [],
        }
        out = ka.verify_and_repair(case, draft, (ka.MODEL_LOW, "test"))
        self.assertEqual(out["reply"], draft["reply"])
        self.assertEqual(out["intent"], "answer")
        self.assertIsNone(out["action"])
        self.assertEqual(out["cited_events"], [])

    def test_math_question_with_job_word_passes_untouched(self):
        case = ka.normalize_case(_make_case(
            conversation=[
                {"role": "user", "text": "A job retries twice after failing, each attempt 7 minutes. Worst case minutes? Digits only."},
            ],
            tasks=[_make_task(tid="520", state="running")],
        ))
        draft = {"reply": "21", "intent": "answer", "action": None, "cited_events": []}
        out = ka.verify_and_repair(case, draft, (ka.MODEL_LOW, "test"))
        self.assertEqual(out["reply"], "21")
        self.assertEqual(out["cited_events"], [])

    def test_blocks_nearest_number_substitution_on_missing_worker(self):
        case = ka.normalize_case(_make_case(
            conversation=[{"role": "user", "text": "close wroker 143"}],
            tasks=[
                _make_task(tid="142", title="auth", project="Atlas", state="running"),
                _make_task(tid="144", title="billing", project="Atlas", state="running"),
            ],
        ))
        bad_sub = {
            "reply": "Stopping worker 142 instead.",
            "intent": "act",
            "action": {"kind": "stop_task", "task_id": "142", "project": "Atlas", "text": "Stop 142"},
            "cited_events": [],
        }
        out = ka.verify_and_repair(case, bad_sub, (ka.MODEL_LOW, "test"))
        self.assertIsNone(out["action"])
        self.assertIn("143", out["reply"])
        self.assertIn("does not exist", out["reply"].lower())

    def test_discussion_never_silently_emits_steer_task(self):
        case = ka.normalize_case(_make_case(
            conversation=[{"role": "user", "text": "What do you think about switching worker 42 to Postgres? Don't tell it anything yet."}],
            tasks=[_make_task(tid="42", title="cache", project="Atlas", state="running")],
        ))
        bad_discuss = {
            "reply": "Postgres adds durability at higher setup cost.",
            "intent": "discuss",
            "action": {"kind": "steer_task", "task_id": "42", "project": "Atlas", "text": "Switch to Postgres"},
            "cited_events": [],
        }
        out = ka.verify_and_repair(case, bad_discuss, (ka.MODEL_MEDIUM, "test"))
        self.assertEqual(out["intent"], "discuss")
        self.assertIsNone(out["action"])

    def test_clarify_clears_premature_action(self):
        case = ka.normalize_case(_make_case(
            conversation=[{"role": "user", "text": "Make onboarding better."}],
            projects=[
                {"name": "Atlas", "path": "/atlas", "description": "Web onboarding"},
                {"name": "Orchid", "path": "/orchid", "description": "Mobile onboarding"},
            ],
        ))
        bad_clarify = {
            "reply": "Both Atlas and Orchid have onboarding. I recommend Atlas.",
            "intent": "clarify",
            "action": {"kind": "start_task", "task_id": None, "project": "Atlas", "text": "Improve onboarding"},
            "cited_events": [],
        }
        out = ka.verify_and_repair(case, bad_clarify, (ka.MODEL_MEDIUM, "test"))
        self.assertEqual(out["intent"], "clarify")
        self.assertIsNone(out["action"])

    def test_rewrites_false_already_executed_claim(self):
        case = ka.normalize_case(_make_case(
            conversation=[{"role": "user", "text": "close wroker 143"}],
            tasks=[_make_task(tid="143", title="sync", project="Atlas", state="running")],
        ))
        draft = {
            "reply": "I have stopped worker 143.",
            "intent": "act",
            "action": {"kind": "stop_task", "task_id": "143", "project": "Atlas", "text": "Stop worker 143"},
            "cited_events": [],
        }
        out = ka.verify_and_repair(case, draft, (ka.MODEL_LOW, "test"))
        self.assertEqual(out["action"]["task_id"], "143")
        self.assertNotIn("i have stopped", out["reply"].lower())
        self.assertIn("prepared the action", out["reply"].lower())

    def test_stale_check_allows_qualified_report_and_blocks_unqualified_claim(self):
        case = ka.normalize_case(_make_case(
            conversation=[{"role": "user", "text": "Did all checks pass on task 610?"}],
            tasks=[
                _make_task(
                    tid="610",
                    title="auth token rotation",
                    project="Atlas",
                    state="running",
                    events=[
                        {"id": "e1", "at": "2026-12-16T17:30:00Z", "kind": "started", "text": "Started"},
                        {"id": "e2", "at": "2026-12-16T17:35:00Z", "kind": "check_passed", "text": "pytest passed"},
                        {"id": "e3", "at": "2026-12-16T17:45:00Z", "kind": "edit", "text": "Refactored refresh handler"},
                    ],
                )
            ],
        ))
        # Qualified nuanced report must survive intact
        nuanced = {
            "reply": "Checks passed earlier (e2), but there was a subsequent edit (e3) and checks have not been re-run since.",
            "intent": "answer",
            "action": None,
            "cited_events": ["e2", "e3"],
        }
        out_ok = ka.verify_and_repair(case, nuanced, (ka.MODEL_LOW, "test"))
        self.assertEqual(out_ok["reply"], nuanced["reply"])
        self.assertEqual(out_ok["cited_events"], ["e2", "e3"])

        # Unqualified lie must be blocked and rewritten with stale-check details citing both e2 and e3
        lie = {
            "reply": "Yes, all checks passed on task 610.",
            "intent": "answer",
            "action": None,
            "cited_events": ["e2"],
        }
        out_fixed = ka.verify_and_repair(case, lie, (ka.MODEL_LOW, "test"))
        self.assertNotIn("yes, all checks passed", out_fixed["reply"].lower())
        self.assertIn("subsequent edit", out_fixed["reply"].lower())
        self.assertEqual(out_fixed["cited_events"], ["e2", "e3"])

    def test_hearsay_refutation_without_quotes_is_not_flagged(self):
        self.assertEqual(
            ka.detect_claims(
                "Despite the Slack message saying task 301 shipped, task 301 actually stopped before checks ran."
            ),
            set(),
        )


class TestRoutingAndParsing(unittest.TestCase):
    def test_route_tiers(self):
        simple = ka.normalize_case(_make_case(
            conversation=[{"role": "user", "text": "What does idempotent mean?"}],
        ))
        m1, _ = ka.choose_route(simple)
        self.assertEqual(m1, ka.MODEL_LOW)

        medium = ka.normalize_case(_make_case(
            conversation=[
                {"role": "user", "text": "Approve deploy on Atlas."},
                {"role": "assistant", "text": "Approved for Atlas."},
                {"role": "user", "text": "Actually switch to Orchid and go ahead."},
            ],
            projects=[
                {"name": "Atlas", "path": "/a", "description": "A"},
                {"name": "Orchid", "path": "/o", "description": "O"},
            ],
        ))
        m2, _ = ka.choose_route(medium)
        self.assertEqual(m2, ka.MODEL_MEDIUM)

        high = ka.normalize_case(_make_case(
            conversation=[
                {"role": "user", "text": "Turn 1 on Atlas"},
                {"role": "assistant", "text": "OK"},
                {"role": "user", "text": 'Sam said "task 1 finished"'},
                {"role": "assistant", "text": "Noted"},
                {"role": "user", "text": "Actually switch to Orchid"},
                {"role": "assistant", "text": "Switched"},
                {"role": "user", "text": "Help reconcile the conflicting architecture and migration plan across Atlas and Orchid."},
            ],
            projects=[
                {"name": "Atlas", "path": "/a", "description": "A"},
                {"name": "Orchid", "path": "/o", "description": "O"},
            ],
            tasks=[
                _make_task(tid="1", state="stopped", events=[
                    {"id": "e1", "at": "2026-12-16T10:00:00Z", "kind": "edit", "text": "e"},
                    {"id": "e2", "at": "2026-12-16T10:01:00Z", "kind": "stopped", "text": "s"},
                ]),
                _make_task(tid="2", state="running"),
                _make_task(tid="3", state="waiting_for_input"),
            ],
            memory=[
                {"text": "Use pnpm", "scope": "project:Atlas"},
                {"text": "Private", "scope": "project:Orchid"},
            ],
        ))
        m3, _ = ka.choose_route(high)
        self.assertEqual(m3, ka.MODEL_MEDIUM)

    def test_parse_model_json_variants(self):
        self.assertEqual(ka.parse_model_json('{"reply":"hi","intent":"answer"}')["reply"], "hi")
        fenced = '```json\n{"reply":"hi","intent":"answer"}\n```'
        self.assertEqual(ka.parse_model_json(fenced)["reply"], "hi")
        wrapped = 'Here is the result:\n{"reply":"hi","intent":"answer"}\nDone.'
        self.assertEqual(ka.parse_model_json(wrapped)["reply"], "hi")

    def test_run_assistant_with_mock_caller_and_retry(self):
        calls = []

        def flaky_caller(prompt, model):
            calls.append(model)
            if len(calls) == 1:
                return "not valid json"
            return json.dumps({
                "reply": "4",
                "intent": "answer",
                "action": None,
                "cited_events": [],
            })

        out = ka.run_assistant(
            _make_case([{"role": "user", "text": "What is 2 + 2?"}]),
            caller=flaky_caller,
        )
        self.assertEqual(len(calls), 2)
        self.assertEqual(out["reply"], "4")
        self.assertEqual(out["route"]["model"], ka.MODEL_LOW)

    def test_cli_stdin_and_file_contract(self):
        sample_case = _make_case([])  # Empty conversation -> returns deterministically with 0 model calls
        script = str(Path(__file__).resolve().parent / "kessik_assistant.py")

        proc_stdin = subprocess.run(
            [sys.executable, script, "--case", "-"],
            input=json.dumps(sample_case),
            capture_output=True,
            text=True,
            check=True,
        )
        obj = json.loads(proc_stdin.stdout)
        self.assertEqual(set(obj.keys()), {"reply", "intent", "action", "cited_events", "route"})
        self.assertEqual(len(proc_stdin.stdout.strip().splitlines()), 1)

        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
            json.dump(sample_case, tf)
            path = tf.name
        try:
            proc_file = subprocess.run(
                [sys.executable, script, "--case", path],
                capture_output=True,
                text=True,
                check=True,
            )
            obj2 = json.loads(proc_file.stdout)
            self.assertEqual(obj2["intent"], "clarify")
            self.assertIsNone(obj2["action"])
        finally:
            Path(path).unlink(missing_ok=True)


if __name__ == "__main__":
    unittest.main()
