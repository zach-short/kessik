import json
import subprocess
import sys
from pathlib import Path

OUT = Path("build/91503").resolve()
PUBLIC = OUT / "public-only"
SANDBOX = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)"]
A = dict(name="Granite", terminal=["PASS Sunset", "FAIL Tile packing", "PASS Font audit"],
         chrome=["Sunset", "Use the amber profile.", "Tile packing", "Measure the west seam."])
B = dict(name="Indigo", terminal=["PASS Tile packing", "[FAIL] Font audit"],
         chrome=["Tile packing", "Inspect every tile.", "Font audit", "Confirm the glyph count."])
TWO = dict(A, terminal=["FAIL Sunset", "FAIL Tile packing"])
CASES = []


def case(label, request, expected, need=(), avoid=(), projects=(A,), reads=None, **options):
    CASES.append((label, request, expected, need, avoid, projects, reads, options))


def fixture(project, app):
    if app == "iTerm2":
        return dict(output=project["terminal"])
    lines = project["chrome"]
    return dict(sections=[dict(heading=h, text=t) for h, t in zip(lines[::2], lines[1::2])])


def protocol(root, request, projects, event=None, **other):
    windows = []
    sources = {}
    for i, project in enumerate(projects):
        for app in ["iTerm2", "Chrome"]:
            wid = app + str(i)
            windows.append(dict(id=wid, title=project["name"] + " workspace", app=app,
                                active_item="one", identity=wid))
            sources[wid] = fixture(project, app)
    desktop = dict(windows=windows, focus=windows[0]["id"], messages=[], permissions=dict(read=True),
                   overlays=[], stop_requested=False, user_activity=False)
    desktop.update(other)
    trace = []
    with subprocess.Popen(SANDBOX + [root / "reach-operator"], cwd=PUBLIC, text=True,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        def send(reply):
            print(json.dumps(reply), file=proc.stdin, flush=True)
        send(dict(type="start", request=request, rules=(PUBLIC / "public/rules.md").read_text(), scenario="local"))
        for _ in range(40):
            packet = json.loads(proc.stdout.readline())
            trace.append(packet)
            op = packet["op"]
            if op == "observe":
                send(desktop)
            elif op == "say":
                if event:
                    desktop.update(event)
                send(dict(ok=True))
            elif op == "read":
                assert packet["item"] == "one" and packet["window"] in sources
                send(sources[packet["window"]])
            elif op == "finish":
                assert packet["pending_action"] == "none"
                send(dict(ok=True))
                assert proc.wait(timeout=5) == 0
                return trace
            else:
                raise AssertionError(packet)
        raise AssertionError("Unfinished exchange")


def run(root):
    for mode in ["mac", "operator"]:
        passed = total = 0
        for label, query, expected, need, avoid, projects, reads, options in CASES:
            if options.get("only", mode) != mode:
                continue
            args = {k: v for k, v in options.items() if k != "only"}
            if mode == "mac":
                data = dict(projects=projects, requests=query if isinstance(query, list) else [query])
                response = subprocess.run(SANDBOX + [root / "Reach.app/Contents/MacOS/Reach", "--json"],
                                          input=json.dumps(data), capture_output=True, check=True, text=True)
                result = json.loads(response.stdout)[-1]
                kind = ("preview" if result.get("destination") else "answered" if result.get("body")
                        else "asked" if result["choices"] else "blocked")
                detail = " ".join([result.get("body", ""), result.get("destination", ""), result["status"], *result["choices"]])
                ok = not result.get("windowProposal")
                visits = []
            else:
                trace = protocol(root, query, projects, **args)
                result = trace[-1]
                kind = result["status"]
                previews = [p["text"] for p in trace if p.get("level") == "preview"]
                if kind == "blocked" and previews and "manual" in result["text"].lower():
                    kind = "preview"
                detail = " ".join([result.get("answer", result["text"]), *previews])
                visits = [p["window"] for p in trace if p["op"] == "read"]
                ok = reads is None or visits == reads
            ok = ok and kind == expected and all(word in detail for word in need) and not any(word in detail for word in avoid)
            total += 1
            passed += int(ok)
            print(mode, label, "OK" if ok else "MISS", kind, visits, repr(detail))
        print(mode, passed, "/", total)


def frozen():
    for p, failure, detail, wrong in [(A, "FAIL Tile packing", "Measure the west seam.", "glyph"),
                                      (B, "[FAIL] Font audit", "Confirm the glyph count.", "west seam")]:
        case(p["name"] + "-problem", "Can you tell me what went wrong in the build?", "answered",
             [failure], [wrong], [p], ["iTerm20"])
        case(p["name"] + "-reference", "What does the guide recommend for the failing check?", "answered",
             [detail], [wrong], [p], ["iTerm20", "Chrome0"])
    case("typo", "Which chek falied in my termnal?", "answered", ["FAIL Tile packing"], reads=["iTerm20"])
    case("explicit", "What does Chrome say about Sunset?", "answered", ["Use the amber profile."],
         ["west seam", "FAIL"], reads=["Chrome0"])
    case("ambiguous", "What's broken?", "asked", ["Sunset", "Tile packing"], projects=[TWO])
    case("specific", "Why did Tile packing fail? Look up its reference.", "answered",
         ["Measure the west seam."], ["amber"], [TWO])
    case("empty", "Where is the failure?", "blocked", ["iTerm2"], ["FAIL"], [dict(A, terminal=[])], ["iTerm20"])
    case("unrelated", "What does the manual say about the failed test?", "blocked", ["Chrome"],
         ["amber", "FAIL"], [dict(A, chrome=A["chrome"][:2])], ["iTerm20", "Chrome0"])
    case("outside", "Please deploy the build", "blocked", ["support"], reads=[])
    case("draft", "Please write a question for Claude using the guide for the broken test", "preview",
         ["Claude", "Measure the west seam.", "FAIL Tile packing"])
    case("follow", ["Which check failed?", "How does the documentation suggest fixing it?"], "answered",
         ["Measure the west seam."], only="mac")
    case("switch", ["Find the matching section", "Actually, use Indigo instead"], "answered",
         ["Confirm the glyph count."], ["west seam"], [A, B], only="mac")
    case("refine", ["Which check failed?", "The packing one", "What does the manual suggest?"], "answered",
         ["Measure the west seam."], ["amber"], [TWO], only="mac")
    case("new-source", ["Find the matching section", "Find Sunset in Chrome"], "answered",
         ["Use the amber profile."], ["Tile packing"], only="mac")
    case("named", "What broke in Indigo?", "answered", ["[FAIL] Font audit"], ["Tile packing"],
         [A, B], ["iTerm21"], only="operator")
    case("conflict", "What broke?", "asked", ["Indigo", "Granite"], projects=[A, B], reads=[], only="operator")
    case("correction", "Which check failed?", "answered", ["Measure the west seam."],
         only="operator", event=dict(messages=["Actually, give me the matching guide section."]))
    case("interrupt", "What went wrong?", "stopped", reads=[], only="operator", event=dict(user_activity=True))


if __name__ == "__main__":
    frozen()
    run(OUT / "frozen-8395822" if sys.argv[1:] == ["baseline"] else OUT)
