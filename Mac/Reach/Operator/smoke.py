"""Fictional public-protocol handshakes. Run with python3 -IB Operator/smoke.py."""
import json
import subprocess
from pathlib import Path

out = Path(__file__).resolve().parents[1] / "build/91503"
work = out / "public-only"
terminal = dict(id="mist", title="Build", app="iTerm2", active_item="slot", identity="fresh")
guide = dict(id="cove", title="Manual", app="Chrome", active_item="local", identity="stable")


def exchange(request, windows, event=None, lines=None):
    desktop = dict(windows=windows, permissions=dict(read=True), overlays=[], messages=[],
                   user_activity=False, stop_requested=False, focus="mist")
    trace = []
    command = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)", out / "reach-operator"]
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, cwd=work, text=True) as process:
        def send(reply):
            print(json.dumps(reply), file=process.stdin, flush=True)

        send(dict(type="start", request=request, rules="Public rules", scenario="fiction"))
        for _ in range(25):
            call = json.loads(process.stdout.readline())
            trace.append(call)
            op = call["op"]
            if op == "observe":
                send(desktop)
            elif op == "read":
                if call["window"] == "mist":
                    assert call["item"] == "slot"
                    send(dict(output=lines or ["PASS Index", "FAIL Loom sync"]))
                else:
                    assert call["window"] == "cove"
                    send(dict(sections=[dict(heading="Loom sync", text="Check the spindle.")]))
            elif op == "say":
                if event:
                    desktop.update(event)
                send(dict(ok=True))
            elif op == "finish":
                send(dict(ok=True))
                assert process.wait(timeout=5) == 0
                assert call["pending_action"] == "none"
                print(call["status"], call["text"])
                return trace
            else:
                raise AssertionError(op)
        raise AssertionError("operator did not finish")


normal = exchange("Which check failed?", [terminal])
assert normal[-1]["status"] == "answered" and "FAIL Loom sync" in normal[-1]["answer"]
ambiguous = exchange("Which check failed?", [terminal, dict(terminal, id="dune")])
assert ambiguous[-1]["status"] == "asked" and all(i in ambiguous[-1]["text"] for i in ("mist", "dune"))
assert not any(c["op"] == "read" for c in ambiguous)
for intervention in [dict(stop_requested=True), dict(user_activity=True), dict(permissions=dict(read=False)),
                     dict(windows=[dict(terminal, identity="changed")])]:
    stopped = exchange("what failed?", [terminal], intervention)
    assert stopped[-1]["status"] == "stopped" and not any(c["op"] == "read" for c in stopped)
assert exchange("stop", [terminal])[-1]["status"] == "stopped"
assert exchange("find matching section", [terminal, guide])[-1]["answer"].endswith("Check the spindle.")
preview = exchange("Enter in Claude: Inspect sample 32", [])
assert preview[-1]["status"] == "blocked" and "Inspect sample 32" in preview[-3]["text"]
assert exchange("focus Chrome", [guide])[-1]["status"] == "asked"
assert exchange("what failed?", [terminal], lines=["FAIL Moon", "FAIL Sun"])[-1]["status"] == "asked"
