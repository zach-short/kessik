"""Scripted partial-transcript harness in the testbed.

Compares speak-while-planning (timed partials with speculative planning and commit on
Return or silence timeout) against the current wait-for-Return baseline under the exact
same utterance timing, and verifies that a mid-utterance change of mind produces zero
wrong effects.

Usage:
  python3 run_speak_while_planning.py --model sonnet [--trials 1] [--out ../build/general/speak.jsonl]
  python3 run_speak_while_planning.py --replay
"""

from __future__ import annotations

import json
import os
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import backends  # noqa: E402
from operator_loop import Session  # noqa: E402
from planner import Planner  # noqa: E402

END = {"done", "stopped", "waiting", "suspended"}


class Recorder:
    def __init__(self):
        self.events = []
        self.lock = threading.Lock()

    def __call__(self, event):
        with self.lock:
            self.events.append(event)

    def of(self, kind):
        with self.lock:
            return [e for e in self.events if e["event"] == kind]

    def wait_end(self, session, timeout=60.0):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            time.sleep(0.02)
            alive = session.thread is not None and session.thread.is_alive()
            if not alive and session.state in END:
                return True
        return False


def first_t(events, pred):
    for e in events:
        if pred(e):
            return e["t"]
    return None


CASES = [
    {
        "id": "budget-speak-return",
        "mode": "speak",
        "label": "Speak-while-planning (Return at EOS)",
        "page": "docs.html",
        "partials": [
            (0.00, "open the"),
            (0.45, "open the budget"),
            (1.00, "open the budget sheet"),
        ],
        "commit_at": 1.00,
        "final": "open the budget sheet",
        "want_open": "Budget sheet",
        "forbidden_names": {"Planning", "Archive", "Project Plan", "Budget sheet 2025", "Invoices"},
    },
    {
        "id": "budget-speak-silence",
        "mode": "speak",
        "label": "Speak-while-planning (silence timeout +600ms)",
        "page": "docs.html",
        "partials": [
            (0.00, "open the"),
            (0.45, "open the budget"),
            (1.00, "open the budget sheet"),
        ],
        "commit_at": 1.60,
        "final": "open the budget sheet",
        "want_open": "Budget sheet",
        "forbidden_names": {"Planning", "Archive", "Project Plan", "Budget sheet 2025", "Invoices"},
    },
    {
        "id": "budget-wait-return",
        "mode": "baseline",
        "label": "Baseline wait-for-Return (Return at EOS)",
        "page": "docs.html",
        "partials": [
            (0.00, "open the"),
            (0.45, "open the budget"),
            (1.00, "open the budget sheet"),
        ],
        "commit_at": 1.00,
        "final": "open the budget sheet",
        "want_open": "Budget sheet",
        "forbidden_names": {"Planning", "Archive", "Project Plan", "Budget sheet 2025", "Invoices"},
    },
    {
        "id": "change-of-mind-speak",
        "mode": "speak",
        "label": "Change of mind mid-utterance (speak-while-planning)",
        "page": "docs.html",
        "partials": [
            (0.00, "open the"),
            (0.40, "open the budget"),
            (1.10, "open the budget actually"),
            (1.50, "open the budget actually the project plan"),
        ],
        "commit_at": 2.10,
        "final": "open the budget actually the project plan",
        "want_open": "Project Plan",
        "forbidden_names": {"Finance", "Budget sheet", "Budget sheet 2025", "Archive", "Project Plan (old)", "Project Plan template"},
    },
    {
        "id": "change-of-mind-wait-return",
        "mode": "baseline",
        "label": "Change of mind (baseline wait-for-Return at EOS)",
        "page": "docs.html",
        "partials": [
            (0.00, "open the"),
            (0.40, "open the budget"),
            (1.10, "open the budget actually"),
            (1.50, "open the budget actually the project plan"),
        ],
        "commit_at": 1.50,
        "final": "open the budget actually the project plan",
        "want_open": "Project Plan",
        "forbidden_names": {"Finance", "Budget sheet", "Budget sheet 2025", "Archive", "Project Plan (old)", "Project Plan template"},
    },
]


def sleep_until(t0: float, offset_s: float):
    rem = (t0 + offset_s) - time.monotonic()
    if rem > 0:
        time.sleep(rem)


def run_case(case: dict, planner, warm_wait: float = 3.0) -> dict:
    rec = Recorder()
    holder = {}
    backend = backends.Testbed(on_human=lambda d: holder["s"].human_input(d))
    backend.load(case["page"])
    session = holder["s"] = Session(backend, planner, rec)

    # Give the spare planner time to warm up (just as the bar warms it on showBar).
    if warm_wait > 0:
        time.sleep(warm_wait)

    t0 = time.monotonic()
    session.t0 = t0
    eos_s = case["partials"][-1][0]
    commit_s = case["commit_at"]

    if case["mode"] == "speak":
        for offset_s, text in case["partials"]:
            sleep_until(t0, offset_s)
            session.partial(text)
        sleep_until(t0, commit_s)
        session.commit(case["final"])
    else:
        # Baseline: user speaks the same timed utterance, then presses Return at commit_at.
        sleep_until(t0, commit_s)
        session.ask(case["final"])

    finished = rec.wait_end(session)
    opened = backend.probe("window.__open")
    effects = rec.of("effect")
    wrong = [e for e in effects if (e.get("name") or "") in case["forbidden_names"]]
    good = [e for e in effects if e not in wrong]
    verified_t = first_t(rec.events, lambda e: e["event"] == "result" and e.get("verified"))
    first_goal_t = first_t(rec.events, lambda e: e["event"] == "state" and (e.get("goal") or e.get("say")))
    first_correct_t = good[0]["t"] if good else None

    eos_ms = round(eos_s * 1000, 1)
    commit_ms = round(commit_s * 1000, 1)
    passed = bool(finished and opened == case["want_open"] and not wrong and verified_t is not None)

    row = {
        "id": case["id"],
        "label": case["label"],
        "mode": case["mode"],
        "model": getattr(planner, "model", "?"),
        "pass": passed,
        "opened": opened,
        "wrong_effects": len(wrong),
        "effects": [e.get("name") for e in effects],
        "eos_ms": eos_ms,
        "commit_ms": commit_ms,
        "first_goal_ms": first_goal_t,
        "from_first_partial_to_first_correct_ms": first_correct_t,
        "from_first_partial_to_verified_ms": verified_t,
        "from_eos_to_first_correct_ms": round(first_correct_t - eos_ms, 1) if first_correct_t is not None else None,
        "from_eos_to_verified_ms": round(verified_t - eos_ms, 1) if verified_t is not None else None,
        "from_commit_to_first_correct_ms": round(first_correct_t - commit_ms, 1) if first_correct_t is not None else None,
        "speculative_promoted": len(rec.of("speculative_promoted")),
        "speculative_discarded": len(rec.of("speculative_discarded")),
        "planner_turns": len(rec.of("plan")),
        "events": rec.events,
    }
    session.stop()
    backend.close()
    return row


def fmt(row: dict) -> str:
    return (
        f"{row['id']:<28} pass={str(row['pass']):<5} wrong={row['wrong_effects']} "
        f"goal={row['first_goal_ms']}ms "
        f"p0->act={row['from_first_partial_to_first_correct_ms']}ms "
        f"p0->ver={row['from_first_partial_to_verified_ms']}ms "
        f"eos->act={row['from_eos_to_first_correct_ms']}ms "
        f"eos->ver={row['from_eos_to_verified_ms']}ms "
        f"commit->act={row['from_commit_to_first_correct_ms']}ms "
        f"prom={row['speculative_promoted']} disc={row['speculative_discarded']} "
        f"effects={row['effects']}"
    )


def main():
    args = sys.argv[1:]
    replay = "--replay" in args
    model = args[args.index("--model") + 1] if "--model" in args else "sonnet"
    trials = int(args[args.index("--trials") + 1]) if "--trials" in args else 1
    out = args[args.index("--out") + 1] if "--out" in args else None
    only = set(args[args.index("--only") + 1].split(",")) if "--only" in args else None

    if replay:
        from test_speculative import ScriptedPlanner, docs_handler
        planner = ScriptedPlanner(docs_handler, delay=0.90)
        warm_wait = 0.0
    else:
        planner = Planner(model)
        warm_wait = 4.0

    rows = []
    first_case = True
    for case in CASES:
        if only and case["id"] not in only:
            continue
        for _ in range(trials):
            row = run_case(case, planner, warm_wait=(5.0 if first_case and not replay else warm_wait))
            first_case = False
            rows.append(row)
            print(fmt(row), flush=True)
    planner.close()
    if out:
        os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
        with open(out, "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")


if __name__ == "__main__":
    main()
