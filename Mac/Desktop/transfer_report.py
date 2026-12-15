"""Read the retained outputs and write an offline report. No model or app calls."""
import base64
from html import escape
import json
from pathlib import Path
import re
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from proof import comparison


def load(path):
    return json.loads(path.read_bytes())


def verify(folder, case, app):
    item = load(folder/"outcome.json")
    assert item["goal"] == case["goal"]
    assert item["original"].rstrip("\n") == case["document"]
    assert item["answer"] == load(folder/"decision.json")["answer"]
    command = case["expected"].split()
    target = command[1]
    words = re.findall("[a-zA-Z]+", item["original"])
    assert words.count(target) == 1
    expected = item["original"]
    fonts = list(item.get("original_fonts", []))
    if command[0] == "replace":
        expected = expected.replace(target, command[2])
    else:
        fonts[words.index(target)] = {"bold": "Helvetica-Bold", "italic": "Helvetica-Oblique"}[command[0]]
    if app == "Chrome":
        saved = load(folder/"saved.json")
        assert [entry["name"] for entry in saved] == item["after"].splitlines()
        assert [entry["url"] for entry in saved] == [f"https://example.invalid/{i}" for i in range(3)]
    if app in ("Godot", "Blender"):
        before, after = load(folder/"scene.json")
        assert [o["name"] for o in after] == item["after"].splitlines()
        for old, new in zip(before, after, strict=True):
            assert {**old, "name": new["name"]} == new
        if app == "Godot":
            raw = (folder/"project/Reach.tscn").read_text()
            assert re.findall(r'\[node name="([^"]+)"', raw)[1:] == item["after"].splitlines()
    accepted = (item["after"] == expected and item.get("fonts", []) == fonts
                and item["seconds"] <= 30 and item["intact"] and not item.get("stop"))
    assert accepted == item["passed"], case["id"]
    if item.get("stop"):
        assert item["original"] == item["after"] and item.get("original_fonts") == item.get("fonts")
    return item


def render(prior, results):
    original = comparison(prior, results)
    cases = load(results/"holdout.json") + load(HERE/"extra.json")
    apps = {}
    replay = []
    rows = ""
    details = ""
    for case in cases:
        app = case["app"].replace("Blender", "Godot")
        name = case["id"].replace("Blender", "Godot")
        folder = results/"transfer"/name
        record = verify(folder, case, app)
        apps.setdefault(app, []).append(record)
        if app == "Godot":
            other = verify(results/"transfer"/case["id"], case, "Blender")
            assert other["answer"] == record["answer"] and other["passed"] == record["passed"]
            replay.append(other)
        status = "Pass" if record["passed"] else ("Stopped" if record.get("stop") else "Wrong")
        visual = ""
        if app == "Chrome":
            encoded = base64.b64encode((folder/"end.png").read_bytes()).decode()
            visual = f'<img src="data:image/png;base64,{encoded}" alt="Reopened Chrome bookmarks">'
        details += f"""<details id="{name}" class="{status}"><summary>
        <b>{status}</b><span>{app}</span>{escape(case['goal'])}<time>{record['seconds']:.2f} s</time></summary>
        <article><p>Expected <code>{escape(case['expected'])}</code> &nbsp; Proposed <code>{escape(record['proposal'])}</code>
        &nbsp; Model time {record['model_seconds']*1000:.0f} ms</p>
        <p>{escape(record.get('stop', 'Verified the saved changes.' if record["passed"] else 'The saved result was wrong.'))}</p>
        <div class="pair"><pre>{escape(record['original'])}</pre><pre>{escape(record['after'])}</pre></div>
        {visual}</article></details>"""
    all_results = []
    for app, group in apps.items():
        all_results.extend(group)
        blocks = "".join(f'<a class="{"Pass" if t["passed"] else ("Stopped" if t.get("stop") else "Wrong")}" href="#{app}-{i+1}">{i+1}</a>'
                         for i,t in enumerate(group))
        successes = [t["seconds"] for t in group if t["passed"]]
        mid = f"{median(successes):.2f} s" if successes else "n/a"
        print(app, len(successes), mid)
        rows += f'<tr><th>{app}</th><td>{blocks}</td><td>{len(successes)} / {len(group)}</td><td>{mid}</td></tr>'
    assert len(all_results) == 20 and len(replay) == 4
    passed = [t for t in all_results if t["passed"]]
    stopped = sum("stop" in t for t in all_results)
    wrong = len(all_results) - len(passed) - stopped
    fresh = median(t["seconds"] for t in passed)
    print("New tasks", len(passed), "median seconds", fresh, "model median seconds",
          median(t["model_seconds"] for t in all_results))
    start, end = original["start"], original["binding"]
    html = f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:">
<title>Kessik Reach | New Mac tasks</title><style>
*{{box-sizing:border-box}}body{{background:#10151d;color:#edf3fc;font:16px/1.55 -apple-system,BlinkMacSystemFont,sans-serif;
font-variant-numeric:tabular-nums;margin:0}}main{{margin:auto;max-width:1140px;padding:26px 5% 76px}}
header,summary,.cards,.pair{{display:flex;align-items:center;gap:16px}}header{{justify-content:space-between;
font-size:20px;font-weight:650;padding:0 0 18px;border-bottom:1px solid #344257}}
header:before{{content:"";border:3px solid #65e3b8;width:12px;height:12px;border-radius:100%}}
small{{font:12px/1.5 Menlo,monospace;color:#b2c1d7}}header small,time{{margin-left:auto}}
h1{{font-size:clamp(32px,5vw,58px);line-height:1.12;letter-spacing:-.04em;margin:36px 0 12px}}
h2{{font-size:24px;letter-spacing:-.02em;margin:28px 0 8px}}p{{color:#c0cfe1;max-width:84ch;margin:10px 0 18px}}
.cards>div,article{{border-radius:12px;background:#1c2635;padding:18px 22px;flex:1}}strong{{display:block;
color:#76e4c3;font-size:36px}}table{{border-collapse:collapse;width:100%}}th,td,summary{{padding:10px 2px;border-bottom:1px solid #334154}}
th{{text-align:left}}thead{{color:#b2c1d7;font-size:14px}}td{{text-align:right}}td:nth-child(2){{text-align:center}}
a,b{{display:inline-block;padding:3px 12px;border-radius:6px;margin:0 3px;text-decoration:none;font-weight:600}}
a.Pass,.Pass b{{background:#19403e;color:#86edd1}}a.Stopped,.Stopped b{{background:#423a29;color:#f8d294}}a.Wrong,.Wrong b{{background:#652e34;color:#ffc2af}}
b,summary span{{min-width:88px;text-align:center;font-size:14px}}summary span,time{{color:#aec1dc}}
summary,a{{cursor:pointer}}summary:focus,a:hover{{outline:2px solid #85edcb}}.pair{{align-items:stretch}}
pre{{background:#111923;border-radius:6px;overflow:auto;font:14px/1.65 Menlo,monospace;flex:1;padding:16px}}
code{{color:#edf3fc}}img{{width:100%;border-radius:8px}}@media(max-width:720px){{header,summary{{flex-wrap:wrap}}
.cards,.pair{{flex-direction:column;align-items:stretch}}td a{{padding:3px 7px}}td,th{{font-size:12px}}}}
</style><main><header>Kessik Reach<small>MAC MINI / LOCAL INFERENCE</small></header>
<h1>How well did Reach handle new tasks?</h1>
<p>Reach handled {len(passed)} of 20 new requests in five Mac apps. Reach stopped without a change on {stopped} requests. It saved an incorrect edit on {wrong} request.
Each test used a separate synthetic document, scene or browser profile.</p>
<div class="cards"><div><small>ORIGINAL CHECKLIST</small><strong>{end['completed'][0]} / 10</strong>Same result on both runs</div>
<div><small>UNSEEN REQUESTS</small><strong>{len(passed)} / 20</strong>One decision per request</div>
<div><small>NEW TASKS COMPLETED</small><strong>{fresh:.2f} s</strong>Median with verification</div></div>
<h2>Results by app</h2>
<table><thead><tr><th>Application</th><td>Request</td><td>Passed</td><td>Median for a pass</td></tr></thead>{rows}</table>
<p>Select a number to inspect the request. Green means pass. Gold means Reach stopped without changing the file. Red means it saved the wrong change.</p>
<h2>Where did it go wrong?</h2>
<p>In <a href="#Numbers-4" style="color:#ffc2af">Numbers task 4</a> Reach changed the team name to Hazel instead of changing its room.
The verifier caught the error after the save. The test used a disposable spreadsheet.
Two other decisions named the right target but stopped because the request omitted its exact name.</p>
<h2>What changed on the checklist?</h2>
<p>Reach checks the words in explicit requests against the proposed action. It corrected two proposals without changing the model weights.
The earlier version passed {start['completed'][0]} tasks in each run. The updated version passed {end['completed'][0]} in each run, with a median of {end['success_ms']} ms.
On the same eight successes the median changed from {original['paired_ms'][0]} to {original['paired_ms'][1]} ms. Two runs cannot establish a speed gain.</p>
<h2>Inspect the requests</h2>{details}
<h2>How to read the results</h2>
<p>Reach used Apple Events for TextEdit, Pages and Numbers. Chrome ran its bookmark manager in a fresh profile.
Godot saved scenes in background mode. Replaying the same four decisions in Blender produced the same outcomes. The replay adds no new tasks.</p>
<p>Times include reading the test data, the local model, app actions and verification. The Apple tests reopen the file several times.
Chrome restarts the profile. The model and fixture setup are outside the timer.
These short tasks do not measure general computer use or establish a comparison with Skydive.</p>
</main><script>for(const a of document.querySelectorAll("a"))a.onclick=()=>document.querySelector(a.hash).open=true</script></html>"""
    (results / "Reach - Mac tasks.html").write_text(html)


if __name__ == "__main__":
    render(*(Path(s).resolve() for s in sys.argv[1:3]))
