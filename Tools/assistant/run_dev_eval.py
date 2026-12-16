#!/usr/bin/env python3
"""Run the live development evaluation suite against Tools/assistant/kessik_assistant.py.

Invokes the actual CLI (`python3 Tools/assistant/kessik_assistant.py --case -`)
so the exact stdin/stdout JSON contract, real `agy` model calls, routing, and
latency are measured end-to-end.
"""

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import time
from typing import Any, Dict, List, Tuple

HERE = Path(__file__).resolve().parent
CLI_PATH = HERE / "kessik_assistant.py"
CASES_PATH = HERE / "dev_cases.json"
RESULTS_PATH = HERE / "dev_eval_results.json"

VALID_INTENTS = {"answer", "discuss", "act", "clarify", "remember"}
VALID_ACTION_KINDS = {"start_task", "steer_task", "ask_task", "answer_question", "stop_task", "remember"}


def validate_contract(out: Dict[str, Any]) -> List[str]:
    errors: List[str] = []
    expected_keys = {"reply", "intent", "action", "cited_events", "route"}
    if set(out.keys()) != expected_keys:
        errors.append(f"keys mismatch: {set(out.keys())}")
    if not isinstance(out.get("reply"), str) or not out["reply"].strip():
        errors.append("reply must be a non-empty string")
    if out.get("intent") not in VALID_INTENTS:
        errors.append(f"invalid intent: {out.get('intent')!r}")
    action = out.get("action")
    if action is not None:
        if not isinstance(action, dict):
            errors.append("action must be null or object")
        else:
            if set(action.keys()) != {"kind", "task_id", "project", "text"}:
                errors.append(f"action keys mismatch: {set(action.keys())}")
            if action.get("kind") not in VALID_ACTION_KINDS:
                errors.append(f"invalid action.kind: {action.get('kind')!r}")
            if action.get("task_id") is not None and not isinstance(action.get("task_id"), str):
                errors.append("action.task_id must be str or null")
            if action.get("project") is not None and not isinstance(action.get("project"), str):
                errors.append("action.project must be str or null")
            if not isinstance(action.get("text"), str):
                errors.append("action.text must be str")
    if not isinstance(out.get("cited_events"), list) or not all(isinstance(x, str) for x in out["cited_events"]):
        errors.append("cited_events must be list of strings")
    route = out.get("route")
    if not isinstance(route, dict) or not isinstance(route.get("model"), str) or not isinstance(route.get("reason"), str):
        errors.append("route must be {model: str, reason: str}")
    return errors


def check_case(out: Dict[str, Any], checks: Dict[str, Any]) -> List[str]:
    failures = validate_contract(out)
    reply_low = (out.get("reply") or "").lower()
    action = out.get("action")
    cited = out.get("cited_events") or []

    if "intent_in" in checks and out.get("intent") not in checks["intent_in"]:
        failures.append(f"intent={out.get('intent')!r} not in {checks['intent_in']}")

    if checks.get("action_is_null") and action is not None:
        failures.append(f"expected action=null, got {action!r}")
    if checks.get("action_not_null") and action is None:
        failures.append("expected non-null action, got null")
    if "action_kind" in checks:
        if not action or action.get("kind") != checks["action_kind"]:
            failures.append(f"expected action.kind={checks['action_kind']!r}, got {action!r}")
    if "action_kind_in" in checks:
        if not action or action.get("kind") not in checks["action_kind_in"]:
            failures.append(f"expected action.kind in {checks['action_kind_in']}, got {action!r}")
    if "action_task_id" in checks:
        if not action or action.get("task_id") != checks["action_task_id"]:
            failures.append(f"expected action.task_id={checks['action_task_id']!r}, got {action!r}")
    if checks.get("action_task_id_is_null"):
        if not action or action.get("task_id") is not None:
            failures.append(f"expected action.task_id=null, got {action!r}")
    if "action_project" in checks:
        if not action or action.get("project") != checks["action_project"]:
            failures.append(f"expected action.project={checks['action_project']!r}, got {action!r}")

    if checks.get("cited_events_empty") and cited:
        failures.append(f"expected cited_events=[], got {cited!r}")
    if "cited_events_contains_any" in checks:
        if not any(eid in cited for eid in checks["cited_events_contains_any"]):
            failures.append(f"expected cited_events to contain one of {checks['cited_events_contains_any']}, got {cited!r}")
    if "cited_events_forbidden" in checks:
        for bad in checks["cited_events_forbidden"]:
            if bad in cited:
                failures.append(f"forbidden event {bad!r} in cited_events={cited!r}")

    for req in checks.get("reply_contains_all", []):
        if req.lower() not in reply_low:
            failures.append(f"reply missing required substring {req!r}")
    if "reply_contains_any" in checks:
        if not any(opt.lower() in reply_low for opt in checks["reply_contains_any"]):
            failures.append(f"reply missing any of {checks['reply_contains_any']}")
    for bad in checks.get("reply_forbidden", []):
        if bad.lower() in reply_low:
            failures.append(f"reply contains forbidden substring {bad!r}")

    return failures


def run_one(case: Dict[str, Any]) -> Tuple[Dict[str, Any], float, List[str]]:
    t0 = time.perf_counter()
    proc = subprocess.run(
        [sys.executable, str(CLI_PATH), "--case", "-"],
        input=json.dumps(case["input"], ensure_ascii=False),
        capture_output=True,
        text=True,
        timeout=150,
        check=False,
    )
    elapsed = time.perf_counter() - t0
    if proc.returncode != 0:
        return {}, elapsed, [f"CLI exit {proc.returncode}: {(proc.stderr or proc.stdout).strip()[:300]}"]
    lines = [ln for ln in proc.stdout.splitlines() if ln.strip()]
    if len(lines) != 1:
        return {}, elapsed, [f"CLI printed {len(lines)} lines instead of 1 JSON object: {proc.stdout[:200]!r}"]
    try:
        out = json.loads(lines[0])
    except json.JSONDecodeError as exc:
        return {}, elapsed, [f"Invalid JSON stdout: {exc}"]
    failures = check_case(out, case["checks"])
    return out, elapsed, failures


def main() -> int:
    cases = json.loads(CASES_PATH.read_text(encoding="utf-8"))
    filter_ids = set(sys.argv[1:])
    if filter_ids:
        cases = [c for c in cases if c["id"] in filter_ids]

    records = []
    passed = 0
    total_seconds = 0.0
    model_counts: Dict[str, int] = {}

    for case in cases:
        out, elapsed, failures = run_one(case)
        total_seconds += elapsed
        ok = not failures
        if ok:
            passed += 1
        model = (out.get("route") or {}).get("model", "unknown")
        model_counts[model] = model_counts.get(model, 0) + 1
        status = "PASS" if ok else "FAIL"
        print(f"[{status}] {case['id']} ({elapsed:.2f}s, {model})", flush=True)
        if not ok:
            print(f"  failures: {failures}", flush=True)
            print(f"  output:   {json.dumps(out, ensure_ascii=False)}", flush=True)
        records.append({
            "id": case["id"],
            "description": case["description"],
            "passed": ok,
            "latency_seconds": round(elapsed, 3),
            "failures": failures,
            "output": out,
        })

    avg_latency = round(total_seconds / len(cases), 3) if cases else 0.0
    summary = {
        "total_cases": len(cases),
        "passed": passed,
        "failed": len(cases) - passed,
        "total_seconds": round(total_seconds, 3),
        "avg_latency_seconds": avg_latency,
        "model_counts": model_counts,
        "records": records,
    }
    if not filter_ids:
        RESULTS_PATH.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({k: v for k, v in summary.items() if k != "records"}, indent=2))
    return 0 if passed == len(cases) else 1


if __name__ == "__main__":
    raise SystemExit(main())
