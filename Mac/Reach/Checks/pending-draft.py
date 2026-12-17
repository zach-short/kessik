import json
import subprocess
from pathlib import Path

OUT = Path("build/91503").resolve()
PUBLIC = OUT / "public-only"
COMMAND = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)", OUT / "reach-operator"]
EXPECTED = "Desktop | FAIL Page order\nPage order - Check the final spread.\nWhat should I check first, and how can I verify the fix?"


def exchange(intervention):
    windows = [dict(id=app, title="Print", identity=f"test-{app}", app=app, active_item="sheet")
               for app in ["Claude", "iTerm2", "Chrome"]]
    desktop = dict(windows=windows, focus="Claude", messages=[], permissions=dict(read=True, type=True),
                   overlays=[], stop_requested=False, user_activity=False)
    target = dict(window="Claude", item="sheet")
    field = dict(draft="", sent=[], editable=True)
    actions = []
    readback = False
    previewed = False
    with subprocess.Popen(COMMAND, cwd=PUBLIC, text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as process:
        def send(value):
            print(json.dumps(value), file=process.stdin, flush=True)

        send(dict(type="start", request="Draft a question for Claude with the guide for the failed check",
                  rules=(PUBLIC / "public/rules.md").read_text(), scenario="print"))
        for _ in range(50):
            packet = json.loads(process.stdout.readline())
            op = packet["op"]
            if op == "observe":
                send(desktop)
            elif op == "say":
                if packet["level"] == "preview":
                    assert not previewed and EXPECTED in packet["text"]
                    previewed = True
                    desktop["messages"].append("Place draft")
                send(dict(ok=True))
            elif op == "read":
                assert packet["item"] == "sheet"
                if packet["window"] == "iTerm2":
                    send(dict(output="FAIL Page order"))
                elif packet["window"] == "Chrome":
                    send(dict(sections={"Margins": "Check the left margin.", "Page order": "Check the final spread."}))
                else:
                    assert packet["window"] == "Claude"
                    readback = bool(actions)
                    send(field)
            elif op == "act":
                assert previewed
                actions.append(packet["kind"])
                if actions == ["type_text"]:
                    assert packet["args"] == dict(expect_identity="test-Claude", text=EXPECTED)
                    if intervention == "stop":
                        desktop["stop_requested"] = True
                    if intervention == "typing":
                        desktop["user_activity"] = True
                    if intervention == "permission":
                        desktop["permissions"]["type"] = False
                    send(dict(ok=True, status="pending", handle="queue", target=target))
                else:
                    assert packet["args"] == dict(handle="queue")
                    if intervention:
                        assert actions == ["type_text", "cancel"]
                        send(dict(ok=True, status="cancelled", target=target))
                    else:
                        assert actions == ["type_text", "poll"]
                        field["draft"] = EXPECTED
                        send(dict(ok=True, status="done", target=target))
            elif op == "finish":
                send(dict(ok=True))
                assert process.wait(timeout=5) == 0
                assert not field["sent"]
                if intervention:
                    assert actions == ["type_text", "cancel"] and not field["draft"]
                    assert packet["status"] == "stopped" and packet["pending_action"] == "cancelled"
                else:
                    assert readback and field["draft"] == EXPECTED
                    assert packet["status"] == "done" and packet["pending_action"] == "landed"
                print(intervention or "completion", actions, packet["pending_action"], repr(field))
                return
            else:
                raise AssertionError(op)
        raise AssertionError("No final state")


for event in ("stop", "typing", "permission", None):
    exchange(event)
