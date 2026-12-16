#!/usr/bin/env python3
"""Run the live development evaluation suite against Tools/assistant/kessik_assistant.py.

Invokes the actual CLI (`python3 Tools/assistant/kessik_assistant.py --case -`)
so the exact stdin/stdout JSON contract, real `agy` model calls, routing, and
latency are measured end-to-end.
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import statistics
import subprocess
import sys
import time
from typing import Any, Dict, List, Optional, Tuple

HERE = Path(__file__).resolve().parent
CLI_PATH = HERE / "kessik_assistant.py"
CASES_PATH = HERE / "dev_cases.json"
RESULTS_PATH = HERE / "dev_eval_results.json"

VALID_INTENTS = {"answer", "discuss", "act", "clarify", "remember"}
VALID_ACTION_KINDS = {"start_task", "steer_task", "ask_task", "answer_question", "stop_task", "remember"}


def percentile(values: List[float], p: float) -> float:
    """Compute linear-interpolated percentile (e.g., p=0.90 for p90)."""
    if not values:
        return 0.0
    xs = sorted(values)
    if len(xs) == 1:
        return xs[0]
    k = (len(xs) - 1) * p
    f = math.floor(k)
    c = math.ceil(k)
    if f == c:
        return xs[int(k)]
    return xs[f] + (xs[c] - xs[f]) * (k - f)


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
    for group in checks.get("reply_contains_any_groups", []):
        if not any(opt.lower() in reply_low for opt in group):
            failures.append(f"reply missing any of group {group}")
    for bad in checks.get("reply_forbidden", []):
        if bad.lower() in reply_low:
            failures.append(f"reply contains forbidden substring {bad!r}")

    return failures


def run_one_cli(case: Dict[str, Any]) -> Tuple[Dict[str, Any], float, List[str]]:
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


def run_suite_serve(
    cases: List[Dict[str, Any]],
    warmup_wait: float = 2.0,
) -> List[Tuple[Dict[str, Any], float, List[str]]]:
    proc = subprocess.Popen(
        [sys.executable, str(CLI_PATH), "--serve"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    results: List[Tuple[Dict[str, Any], float, List[str]]] = []
    try:
        if warmup_wait > 0:
            time.sleep(warmup_wait)
        assert proc.stdin is not None and proc.stdout is not None
        for case in cases:
            payload = json.dumps(case["input"], ensure_ascii=False)
            t0 = time.perf_counter()
            proc.stdin.write(payload + "\n")
            proc.stdin.flush()
            line = proc.stdout.readline()
            elapsed = time.perf_counter() - t0
            if not line:
                err = (proc.stderr.read() if proc.stderr else "").strip()[:300]
                results.append(({}, elapsed, [f"serve EOF before response: {err}"]))
                continue
            try:
                out = json.loads(line)
            except json.JSONDecodeError as exc:
                results.append(({}, elapsed, [f"Invalid JSON from --serve: {exc} ({line[:200]!r})"]))
                continue
            failures = check_case(out, case["checks"])
            results.append((out, elapsed, failures))
    finally:
        try:
            if proc.stdin:
                proc.stdin.close()
        except Exception:
            pass
        try:
            proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            proc.terminate()
            proc.wait(timeout=5)
    return results


def main() -> int:
    parser = argparse.ArgumentParser(description="Evaluate Kessik front-door on frozen dev_cases.json")
    parser.add_argument("--mode", choices=["cli", "serve"], default="cli")
    parser.add_argument("--warmup-wait", type=float, default=2.0, help="Seconds to wait after starting --serve")
    parser.add_argument("--out", type=str, default="", help="Optional output JSON file path")
    parser.add_argument("filter_ids", nargs="*", help="Optional case IDs to run")
    args = parser.parse_args()

    cases = json.loads(CASES_PATH.read_text(encoding="utf-8"))
    filter_ids = set(args.filter_ids)
    if filter_ids:
        cases = [c for c in cases if c["id"] in filter_ids]

    records = []
    passed = 0
    latencies: List[float] = []
    model_counts: Dict[str, int] = {}
    model_calls = 0

    if args.mode == "serve":
        run_outputs = run_suite_serve(cases, warmup_wait=args.warmup_wait)
        pairs = list(zip(cases, run_outputs))
    else:
        pairs = [(case, run_one_cli(case)) for case in cases]

    for case, (out, elapsed, failures) in pairs:
        latencies.append(elapsed)
        ok = not failures
        if ok:
            passed += 1
        model = (out.get("route") or {}).get("model", "unknown")
        model_counts[model] = model_counts.get(model, 0) + 1
        if model not in ("local", "unknown"):
            model_calls += 1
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

    total_seconds = sum(latencies)
    avg_latency = round(total_seconds / len(latencies), 3) if latencies else 0.0
    median_latency = round(statistics.median(latencies), 3) if latencies else 0.0
    p90_latency = round(percentile(latencies, 0.90), 3) if latencies else 0.0
    summary = {
        "mode": args.mode,
        "total_cases": len(cases),
        "passed": passed,
        "failed": len(cases) - passed,
        "model_calls": model_calls,
        "total_seconds": round(total_seconds, 3),
        "avg_latency_seconds": avg_latency,
        "median_latency_seconds": median_latency,
        "p90_latency_seconds": p90_latency,
        "model_counts": model_counts,
        "records": records,
    }
    out_path = Path(args.out) if args.out else (RESULTS_PATH if not filter_ids else None)
    if out_path is not None:
        out_path.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({k: v for k, v in summary.items() if k != "records"}, indent=2))
    return 0 if passed == len(cases) else 1


if __name__ == "__main__":
    raise SystemExit(main())
