"""Deterministic unit & replay tests for speak-while-planning (0 model calls).

Covers speculative partial classification, commit promotion, change-of-mind discarding
(mid-stream and post-plan), suffix-extension safety (continue vs done vs type vs visible
element), Stop, cancel_speculative, human takeover, and sensitive-action approval.
"""

from __future__ import annotations

import json
import os
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import backends  # noqa: E402
from operator_loop import (  # noqa: E402
    Session,
    is_plan_compatible,
    is_speculatable,
    partial_relation,
)


class ScriptedPlanner:
    """Deterministic streaming planner with controllable delay and kill tracking."""

    model = "scripted"

    def __init__(self, handler, delay=0.15, stream_chunks=True):
        self.handler = handler
        self.delay = delay
        self.stream_chunks = stream_chunks
        self.calls: list[dict] = []
        self.killed = 0
        self.lock = threading.Lock()

    def refill(self):
        pass

    def take(self):
        outer = self

        class WarmScripted:
            model = "scripted"

            def __init__(self):
                self._killed = threading.Event()
                self.turn = 0

            def ask(self, content, on_text=None):
                t0 = time.monotonic()
                payload = json.loads(content)
                with outer.lock:
                    outer.calls.append(payload)
                reply = outer.handler(payload, self.turn)
                self.turn += 1
                if reply is None:
                    return None, time.monotonic() - t0
                text = reply if isinstance(reply, str) else json.dumps(reply)
                if outer.stream_chunks and on_text:
                    # Stream in 3 chunks so mid-stream commit/cancel can be exercised.
                    n = len(text)
                    cuts = [n // 3, (2 * n) // 3, n]
                    step = outer.delay / len(cuts)
                    for cut in cuts:
                        if self._killed.wait(step):
                            return None, time.monotonic() - t0
                        on_text(text[:cut])
                else:
                    if self._killed.wait(outer.delay):
                        return None, time.monotonic() - t0
                if self._killed.is_set():
                    return None, time.monotonic() - t0
                return text, time.monotonic() - t0

            def kill(self):
                if not self._killed.is_set():
                    self._killed.set()
                    with outer.lock:
                        outer.killed += 1

        return WarmScripted()

    def close(self):
        pass


class Recorder:
    def __init__(self):
        self.events = []
        self.lock = threading.Lock()

    def __call__(self, e):
        with self.lock:
            self.events.append(e)

    def of(self, kind):
        with self.lock:
            return [e for e in self.events if e["event"] == kind]

    def wait_end(self, session, timeout=10.0):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            time.sleep(0.02)
            alive = session.thread is not None and session.thread.is_alive()
            if not alive and session.state in ("done", "stopped", "waiting", "suspended", "idle"):
                return True
        return False


def docs_handler(payload, turn):
    req = payload["request"].lower()
    obs = payload["observation"]
    elements = {e["name"]: e["id"] for e in obs.get("elements", [])}
    # Handle mid-utterance self-corrections.
    if "actually" in req:
        req = req.split("actually", 1)[1].strip()
    if "project plan" in req or "plan" in req and "budget" not in req:
        if "Project Plan" in elements:
            return {
                "target": {"computer": "this Mac", "app": "Reach testbed window", "window": obs.get("window")},
                "say": "Opening Project Plan.",
                "actions": [{"do": "click", "element": elements["Project Plan"]}],
                "expect": {"title_contains": "Project Plan"},
                "status": "done",
            }
        return {
            "target": {"computer": "this Mac", "app": "Reach testbed window", "window": obs.get("window")},
            "say": "Opening Planning folder for Project Plan.",
            "actions": [{"do": "click", "element": elements["Planning"]}],
            "expect": {"text_contains": "Folder: Planning"},
            "status": "continue",
        }
    if "budget" in req:
        if "2025" in req and "Budget sheet 2025" in elements:
            return {
                "target": {"computer": "this Mac", "app": "Reach testbed window", "window": obs.get("window")},
                "say": "Opening Budget sheet 2025.",
                "actions": [{"do": "click", "element": elements["Budget sheet 2025"]}],
                "expect": {"title_contains": "Budget sheet 2025"},
                "status": "done",
            }
        if "Budget sheet" in elements:
            return {
                "target": {"computer": "this Mac", "app": "Reach testbed window", "window": obs.get("window")},
                "say": "Opening Budget sheet.",
                "actions": [{"do": "click", "element": elements["Budget sheet"]}],
                "expect": {"title_contains": "Budget sheet"},
                "status": "done",
            }
        return {
            "target": {"computer": "this Mac", "app": "Reach testbed window", "window": obs.get("window")},
            "say": "Opening Finance folder for the budget.",
            "actions": [{"do": "click", "element": elements["Finance"]}],
            "expect": {"text_contains": "Folder: Finance"},
            "status": "continue",
        }
    return None


def test_pure_rules():
    assert not is_speculatable("")
    assert not is_speculatable("open")
    assert not is_speculatable("open the")
    assert not is_speculatable("open the budget actually")
    assert not is_speculatable("open the budget actually the")
    assert not is_speculatable("find videos about")
    assert is_speculatable("open the budget")
    assert is_speculatable("open the budget sheet")
    assert is_speculatable("open Chrome")
    assert is_speculatable("open the budget actually the project plan")

    obs_root = {"elements": [
        {"id": "e1", "name": "Planning", "role": "link"},
        {"id": "e2", "name": "Finance", "role": "link"},
        {"id": "e3", "name": "Archive", "role": "link"},
    ]}
    assert partial_relation("open the budget", "open the budget", obs_root) == "same"
    assert partial_relation("open the budget", "open the budget please", obs_root) == "same"
    assert partial_relation("open the budget", "open the budget sheet", obs_root) == "extends"
    assert partial_relation("open the budget", "open the budget actually the plan", obs_root) == "changed"
    assert partial_relation("open the budget", "open the project plan", obs_root) == "changed"
    assert partial_relation("open the budget", "open the budget in Archive", obs_root) == "changed"
    assert partial_relation("open the budget actually the project",
                            "open the budget actually the project plan", obs_root) == "extends"

    cont_plan = {"status": "continue", "actions": [{"do": "click", "element": "e2"}]}
    done_plan = {"status": "done", "actions": [{"do": "click", "element": "e2"}]}
    type_plan = {"status": "continue", "actions": [{"do": "type", "element": "e1", "text": "hello"}]}
    sens_obs = {"elements": [{"id": "e9", "name": "Send", "role": "button"}]}
    sens_plan = {"status": "continue", "actions": [{"do": "click", "element": "e9"}]}

    assert is_plan_compatible("open the budget", "open the budget sheet", cont_plan, obs_root)
    assert not is_plan_compatible("open the budget", "open the budget sheet", done_plan, obs_root)
    assert is_plan_compatible("open the budget sheet", "open the budget sheet", done_plan, obs_root)
    assert not is_plan_compatible("write hello", "write hello world", type_plan, obs_root)
    assert not is_plan_compatible("send message", "send message now please to bob", sens_plan, sens_obs)
    assert not is_plan_compatible("open the budget", "open the budget in Archive", cont_plan, obs_root)
    from planner import parse
    multi = '{"say": "first", "expect": {"text_contains": "Budget sheet"}, "status": "done"}\nWait, fix:\n{"say": "fixed", "expect": {"title_contains": "Budget sheet"}, "status": "done"}'
    parsed = parse(multi)
    assert parsed is not None and parsed["expect"] == {"title_contains": "Budget sheet"}
    print("PASS test_pure_rules")


def test_suffix_promotion_in_testbed():
    backend = backends.Testbed()
    backend.load("docs.html")
    rec = Recorder()
    planner = ScriptedPlanner(docs_handler, delay=0.18)
    session = Session(backend, planner, rec)

    # Partial 1: too incomplete -> no planner call yet.
    session.partial("open the")
    time.sleep(0.05)
    assert len(planner.calls) == 0, f"should not speculate on 'open the', got {planner.calls}"
    assert len(rec.of("effect")) == 0

    # Partial 2: actionable -> speculative planning starts and finishes, ZERO effects before commit!
    session.partial("open the budget")
    time.sleep(0.32)
    assert len(planner.calls) == 1
    assert len(rec.of("effect")) == 0, "speculative planning must NEVER execute effects before commit"
    # Goal should already be shown in listening state!
    goals = [e for e in rec.of("state") if e.get("state") == "listening" and e.get("goal")]
    assert goals, f"expected interpreted goal while listening, got {rec.of('state')}"

    # Partial 3: clean suffix extension -> keeps speculative plan alive without restarting!
    session.partial("open the budget sheet")
    time.sleep(0.05)
    assert len(planner.calls) == 1
    assert len(rec.of("effect")) == 0

    # Commit: promotes ready Turn 0 immediately!
    t_commit = time.monotonic()
    session.commit("open the budget sheet")
    assert rec.wait_end(session)
    effects = rec.of("effect")
    assert len(effects) == 2
    assert effects[0]["name"] == "Finance"
    assert effects[1]["name"] == "Budget sheet"
    assert backend.probe("window.__open") == "Budget sheet"
    promoted = rec.of("speculative_promoted")
    assert len(promoted) == 1
    # Verify Turn 0 executed quickly after commit (without re-running a 180ms Turn 0).
    first_effect_after_commit_ms = effects[0]["t"] - ((t_commit - session.t0) * 1000)
    assert first_effect_after_commit_ms < 120, f"expected immediate promoted effect, got {first_effect_after_commit_ms}ms"
    assert len(planner.calls) == 2, f"expected only 2 planner turns total, got {len(planner.calls)}"
    assert planner.calls[1]["request"] == "open the budget sheet"
    session.stop()
    backend.close()
    print(f"PASS test_suffix_promotion_in_testbed (commit->first_effect={first_effect_after_commit_ms:.1f}ms)")


def test_change_of_mind_post_plan_and_mid_stream():
    for label, pause_before_change in [("mid_stream", 0.08), ("post_plan", 0.30)]:
        backend = backends.Testbed()
        backend.load("docs.html")
        rec = Recorder()
        planner = ScriptedPlanner(docs_handler, delay=0.18)
        session = Session(backend, planner, rec)

        session.partial("open the")
        time.sleep(0.03)
        session.partial("open the budget")
        time.sleep(pause_before_change)
        assert len(rec.of("effect")) == 0, f"{label}: effect leaked before change of mind"

        # Change of mind!
        session.partial("open the budget actually the project plan")
        time.sleep(0.08)
        assert len(rec.of("effect")) == 0, f"{label}: effect leaked during replan"
        assert rec.of("speculative_discarded"), f"{label}: expected speculative_discarded event"

        session.commit("open the budget actually the project plan")
        assert rec.wait_end(session)
        effects = rec.of("effect")
        names = [e["name"] for e in effects]
        assert "Finance" not in names and "Budget sheet" not in names, f"{label}: wrong effects {names}"
        assert names == ["Planning", "Project Plan"], f"{label}: unexpected effects {names}"
        assert backend.probe("window.__open") == "Project Plan"
        assert any(r.get("verified") for r in rec.of("result"))
        session.stop()
        backend.close()
        print(f"PASS test_change_of_mind_{label} (effects={names}, killed={planner.killed})")


def test_done_plan_extension_rejected_zero_wrong_effects():
    """Already inside Finance: partial 'open the budget' -> done(Budget sheet);
    commit 'open the budget sheet 2025' MUST NOT click Budget sheet."""
    backend = backends.Testbed()
    backend.load("docs.html")
    # Pre-open Finance folder via testbed click so both Budget sheet and Budget sheet 2025 are visible.
    obs = backend.observe()
    fin = next(e for e in obs["elements"] if e["name"] == "Finance")
    backend.act({"do": "click", "element": fin["id"]})

    rec = Recorder()
    planner = ScriptedPlanner(docs_handler, delay=0.12)
    session = Session(backend, planner, rec)

    session.partial("open the budget")
    time.sleep(0.22)
    assert len(rec.of("effect")) == 0
    # Commit with qualifier 2025 -> MUST discard the done(Budget sheet) plan and replan!
    session.commit("open the budget sheet 2025")
    assert rec.wait_end(session)
    names = [e["name"] for e in rec.of("effect")]
    assert names == ["Budget sheet 2025"], f"wrong effects on qualifier refinement: {names}"
    assert backend.probe("window.__open") == "Budget sheet 2025"
    assert rec.of("speculative_discarded")
    session.stop()
    backend.close()
    print(f"PASS test_done_plan_extension_rejected_zero_wrong_effects (effects={names})")


def test_stop_cancel_and_human_takeover_during_speculation():
    # 1. Stop during speculation
    backend = backends.Testbed()
    backend.load("docs.html")
    rec = Recorder()
    planner = ScriptedPlanner(docs_handler, delay=0.20)
    session = Session(backend, planner, rec)
    session.partial("open the budget")
    time.sleep(0.08)
    session.stop()
    time.sleep(0.25)
    assert len(rec.of("effect")) == 0
    assert session.state == "stopped"
    backend.close()

    # 2. cancel_speculative (e.g. manual edit in bar)
    backend = backends.Testbed()
    backend.load("docs.html")
    rec = Recorder()
    planner = ScriptedPlanner(docs_handler, delay=0.20)
    session = Session(backend, planner, rec)
    session.partial("open the budget")
    time.sleep(0.08)
    session.cancel_speculative()
    time.sleep(0.25)
    assert len(rec.of("effect")) == 0
    assert session.state == "idle"
    assert rec.of("speculative_discarded")
    backend.close()

    # 3. Human takeover during speculation
    backend = backends.Testbed()
    backend.load("docs.html")
    rec = Recorder()
    planner = ScriptedPlanner(docs_handler, delay=0.20)
    session = Session(backend, planner, rec)
    session.partial("open the budget")
    time.sleep(0.08)
    session.human_input("keydown")
    time.sleep(0.25)
    assert len(rec.of("effect")) == 0
    assert session.state == "suspended"
    backend.close()
    print("PASS test_stop_cancel_and_human_takeover_during_speculation")


def test_sensitive_action_still_needs_approval_after_speculation():
    backend = backends.Testbed()
    backend.load("chat.html")
    rec = Recorder()

    def chat_handler(payload, turn):
        obs = payload["observation"]
        els = {e["name"]: e["id"] for e in obs.get("elements", [])}
        field = next(e["id"] for e in obs.get("elements", []) if e.get("role") == "field")
        return {
            "target": {"computer": "this Mac", "app": "Reach testbed window", "window": obs.get("window")},
            "say": "Typing message and sending to Dana.",
            "actions": [
                {"do": "type", "element": field, "text": "I will be late"},
                {"do": "click", "element": els["Send"]},
            ],
            "expect": {"text_contains": "I will be late"},
            "status": "done",
        }

    planner = ScriptedPlanner(chat_handler, delay=0.12)
    session = Session(backend, planner, rec, approval_timeout=0.3)
    session.partial("send Dana a message saying I will be late")
    time.sleep(0.20)
    assert len(rec.of("effect")) == 0
    assert backend.probe("window.__sent") == []
    session.commit("send Dana a message saying I will be late")
    assert rec.wait_end(session)
    assert backend.probe("window.__sent") == [], "sensitive Send must never fire without Approve"
    assert rec.of("declined"), "expected silence decline on Send"
    session.stop()
    backend.close()
    print("PASS test_sensitive_action_still_needs_approval_after_speculation")


if __name__ == "__main__":
    test_pure_rules()
    test_suffix_promotion_in_testbed()
    test_change_of_mind_post_plan_and_mid_stream()
    test_done_plan_extension_rejected_zero_wrong_effects()
    test_stop_cancel_and_human_takeover_during_speculation()
    test_sensitive_action_still_needs_approval_after_speculation()
    print("ALL DETERMINISTIC SPECULATIVE TESTS PASSED")
