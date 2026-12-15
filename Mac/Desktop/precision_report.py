"""Recompute the comparison from saved evidence. Build a self-contained local report."""
from html import escape
import json
from pathlib import Path
import re
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from audit_saved import verify_inventory
from transfer_report import load, verify


def audit_apple(folder, data):
    saved = data["after"] + "\n##" + "|".join(data["fonts"])
    assert (folder/"audit.txt").read_text() == saved
    initial = data["original"] + "\n##" + "|".join(data["original_fonts"])
    assert (folder/"observed.txt").read_text() == initial + "\nREADY"


def fresh_result(folder, case):
    data = load(folder/"outcome.json")
    assert data["original"] == case["document"] and data["goal"] == case["goal"]
    assert data["answer"] == load(folder/"decision.json")["answer"]
    after, before = data["after"], data["original"]
    if case["app"] == "Chrome":
        saved = load(folder/"saved.json")
        assert [b["name"] for b in saved] == after.splitlines()
        assert [(b["type"], b["url"]) for b in saved] == [
            ("url", f"https://example.invalid/{i}") for i in range(3)]
    elif case["app"] == "Godot":
        start, end = load(folder/"scene.json")
        assert [b["name"] for b in start] == before.splitlines()
        assert [b["name"] for b in end] == after.splitlines()
        for left, right in zip(start, end, strict=True):
            assert {**left, "name": right["name"]} == right
        scene = (folder/"project/Reach.tscn").read_text()
        assert re.findall(r'\[node name="([^"]+)"', scene)[1:] == after.splitlines()
    else:
        audit_apple(folder, data)
    fonts = [case.get("fonts", {}).get(str(i), old)
             for i, old in enumerate(data.get("original_fonts", []), 1)]
    stopped = bool(data.get("stop"))
    if stopped:
        assert before == after and data.get("original_fonts") == data.get("fonts")
    accepted = all([after == case["after"], case.get("refuse", False) == stopped,
                    data.get("fonts", []) == fonts, data["intact"], data["seconds"] <= 30])
    assert data["passed"] == accepted
    return data


def compare(root):
    verify_inventory(root)
    locked = load(root/"base/holdout.json") + load(root/"base/extra.json")
    runs = {}
    for run in ("base", "base2", "two", "twob", "three", "threeb"):
        results = {}
        for case in locked:
            app = case["app"].replace("Blender", "Godot")
            name = case["id"].replace("Blender", "Godot")
            folder = root/run/"transfer"/name
            record = verify(folder, case, app)
            if run in ("three", "threeb") and "fonts" in record:
                audit_apple(folder, record)
            results[name] = record
        assert len(results) == 20
        runs[run] = results
    compound = load(HERE/"compound.json") + load(HERE/"compound_scene.json")
    assert len(compound) == len({c["id"] for c in compound}) == 19
    for key in ("goal", "document"):
        assert not {c[key] for c in locked} & {c[key] for c in compound}
    fresh = [(case, fresh_result(root/"compound/transfer"/case["id"], case)) for case in compound]
    for run in ("alt1", "alt2"):
        for c in locked:
            if c["app"] == "Blender":
                assert verify(root/run/c["id"], c, "Blender")["passed"]
    return runs, fresh


def pairing(runs, first, second):
    rows = [tuple(runs[k][name] for k in ("base", "base2", first, second)) for name in runs["base"]]
    shared = [[r["seconds"] for r in row] for row in rows if all(r["passed"] for r in row)]
    return dict(n=len(shared), speed=median(median(x[:2])/median(x[2:]) for x in shared),
                passes=[median(x[i]/x[i+2] for x in shared) for i in [0, 1]])


def summary(items):
    good = [t for t in items if t["passed"]]
    return dict(passed=len(good), count=len(items), stopped=sum(bool(t.get("stop")) for t in items),
                wrong=sum(not t["passed"] and not t.get("stop") for t in items),
                total=sum(t["seconds"] for t in items), median=median(t["seconds"] for t in good),
                maximum=max(t["seconds"] for t in items), model=sum(bool(t["model_seconds"]) for t in items),
                wall=sum(t["wall_seconds"] for t in items) if all("wall_seconds" in t for t in items) else None)


def sample(name, data, history="", case=None):
    status = ("Safe stop" if data.get("stop") else "Pass") if data["passed"] else (
        "Stopped" if data.get("stop") else "Wrong")
    color = "good" if data["passed"] else "miss"
    goal = escape(data["goal"])
    changes = [f"Word {n} to {new}" for n, (old, new) in enumerate(
        zip(data.get("original_fonts", []), data.get("fonts", []), strict=True), 1) if old != new]
    cells = [e["cell"] + " " + e["old"] + " to " + e["new"] for e in data["edits"] if e["cell"]]
    info = changes + cells
    reason = data.get("stop") or data["answer"]
    choices = [x["answer"] for x in data["choices"]]
    route = "Direct rule" if not choices else "Local model selected " + ", ".join(choices)
    expected = ""
    if case and not data["passed"]:
        expected = "<p>Expected saved text</p><pre>" + escape(case["after"]) + "</pre>"
        if case.get("fonts"):
            expected += "<p>Expected fonts by word number &nbsp; " + escape(json.dumps(case["fonts"])) + "</p>"
    return f"""<details class="{color}"><summary><span>{escape(name)}</span><b>{goal}</b>
        <em>{status}</em><time>{data['seconds']:.2f} s</time></summary>
        <div class="inside">{history}<p>{escape(route)} &nbsp; / &nbsp; {escape(reason)}</p>
        <div class="pair"><div>Original<pre>{escape(data['original'])}</pre></div>
        <div>Saved<pre>{escape(data['after'])}</pre></div></div>
        <p>{escape(" | ".join(info))}</p>{expected}</div></details>"""


def render(root):
    runs, fresh = compare(root)
    stats = {name: summary(list(data.values())) for name, data in runs.items()}
    tasks = [(c, r) for c, r in fresh if not c.get("refuse")]
    controls = [(c, r) for c, r in fresh if c.get("refuse")]
    new = summary([r for c, r in tasks])
    safe = summary([r for c, r in controls])
    paired = pairing(runs, "three", "threeb")
    previous = pairing(runs, "two", "twob")
    metrics = dict(runs=stats, paired=paired, intermediate=previous, new=new, safety=safe)
    (root/"summary.json").write_text(json.dumps(metrics, indent=2) + "\n")
    baseline = stats["base"]
    first, second = stats["three"], stats["threeb"]
    chart = ""
    for run, label in zip(runs, ["Original 1", "Original 2", "One session 1", "One session 2",
                                   "Background 1", "Background 2"], strict=True):
        t = stats[run]
        width = 100*t["total"]/max(r["total"] for r in stats.values())
        chart += f"""<div class="barline"><span>{label}</span><div><i class="{run}" style="width:{width}%"></i></div>
            <time>{t['total']:.2f} s</time><b>{t['passed']}/20</b></div>"""
    known = ""
    for name, item in runs["three"].items():
        before = runs["base"][name]
        def times(a, b):
            return " / ".join(f"{runs[r][name]['seconds']:.3f} s" for r in (a, b))
        history = (f"<p>Original {times('base','base2')} &nbsp; &middot; &nbsp; "
                   f"One session {times('two','twob')} &nbsp; &middot; &nbsp; "
                   f"Background {times('three','threeb')}</p>")
        if not before["passed"]:
            state = "Stopped" if before.get("stop") else "Wrong change"
            history += f"<p>Original &nbsp; {state} &nbsp; {escape(before['answer'])}</p>"
        assert item["after"] == runs["threeb"][name]["after"]
        known += sample(name, item, history)
    def group(cases):
        return "".join(sample(c["app"] + " / " + c["id"], r, case=c) for c, r in cases)
    body = f"""<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>Reach | Desktop benchmark</title><style>
*{{box-sizing:border-box}}body{{margin:0;background:#f3f5f7;color:#172332;font:15px/1.5 -apple-system,BlinkMacSystemFont,sans-serif}}
main{{width:min(1030px,94%);margin:auto;padding:38px 0 64px}}header{{display:flex;justify-content:space-between;align-items:center}}
small,header,.barline,time,summary span{{font-size:13px;font-variant-numeric:tabular-nums}}header{{letter-spacing:.08em;font-weight:600}}
a{{color:#1852b3;text-underline-offset:.2em}}nav{{display:flex;gap:16px;flex-wrap:wrap;margin:20px 0}}
h1{{font-size:clamp(32px,5vw,50px);line-height:1.07;letter-spacing:-.045em;margin:32px 0 14px}}
h2{{font-size:24px;letter-spacing:-.025em;margin:32px 0 8px}}p{{margin:8px 0 14px;color:#465769;max-width:88ch}}
.grid,.pair{{display:grid;grid-template-columns:repeat(4,1fr);gap:12px}}.pair{{grid-template-columns:1fr 1fr}}
section,article,details{{background:#fff;border:1px solid #dde3eb;border-radius:14px}}
article,section{{padding:19px 22px}}article:first-child{{background:#163d75;color:white;border-color:#163d75}}
strong{{display:block;font-size:clamp(28px,4vw,40px);letter-spacing:-.04em;font-weight:630}}
.barline{{display:grid;grid-template-columns:120px 1fr 74px 56px;align-items:center;gap:12px;padding:6px 0}}
.barline div,i{{height:10px;border-radius:7px;background:#eef1f5}}i{{display:block;background:#a4afbf}}
i.two,i.twob{{background:#76a6df}}i.three,i.threeb{{background:#205cb8}}time,.barline b{{text-align:right}}
details{{margin:6px 0;overflow:hidden;border-radius:10px}}summary{{cursor:pointer;display:grid;align-items:center;gap:14px;
grid-template-columns:156px 1fr 78px 58px;padding:14px 16px}}summary:hover,details[open] summary{{background:#ebf2fd}}
summary span{{color:#29568c}}summary span:before{{content:"+";margin-right:8px}}details[open] span:before{{content:"-"}}
summary b{{font-weight:500}}em{{font-style:normal;color:#08774e;text-align:right;font-size:13px}}.miss em{{color:#a34716}}
.inside{{padding:5px 17px 14px;font-size:14px}}pre{{background:#f1f4f8;padding:11px;border-radius:8px;white-space:pre-wrap;
overflow-wrap:anywhere;tab-size:12;font:12px/1.65 ui-monospace,monospace}}footer{{margin-top:34px;color:#465769}}
@media(max-width:720px){{.grid{{grid-template-columns:1fr 1fr}}.pair{{grid-template-columns:1fr}}article,section{{padding:12px}}
summary{{grid-template-columns:1fr 66px 54px;gap:6px;padding:12px}}summary b{{grid-row:2;grid-column:1/-1}}
summary span{{overflow-wrap:anywhere}}.barline{{grid-template-columns:85px 1fr 58px 42px;font-size:12px;gap:5px}}time{{font-size:12px}}}}
</style><main id="top"><header><span>KESSIK &nbsp; / &nbsp; REACH</span><span>MAC MINI &nbsp; / &nbsp; LOCAL</span></header>
<h1>Desktop benchmark</h1>
<p>Reach completed {first['passed']} of 20 familiar requests in the first run and {second['passed']} in the second.
The original version completed {baseline['passed']} each time. In Numbers, Reach changed the room in C2 and kept the team name in A2.</p>
<nav><a href="#timing">Timing</a><a href="#new">New tasks</a><a href="#safety">Safety checks</a><a href="#known">Original tasks</a></nav>
<div class="grid"><article>Original tasks<strong>{first['passed']}/20</strong><small>Each of two runs</small></article>
<article>Paired speedup<strong>{paired['speed']:.2f}x</strong><small>{paired['n']} shared successes</small></article>
<article>New tasks<strong>{new['passed']}/{new['count']}</strong><small>One attempt each</small></article>
<article>Safety checks<strong>{safe['passed']}/{safe['count']}</strong><small>No changes allowed</small></article></div>
<h2 id="timing">Time for all 20 requests</h2><section>{chart}</section>
<p>Each bar adds the measured seconds for every request, including stops and errors. The clock includes observation, planning, editing and
verification. The apps reopen the saved files. Fixture setup, app permission waits and model warmup are outside the clock.</p>
<p>For each shared success, divide the original median time by the new median time. The median of those ratios was
{previous['speed']:.2f}x with one session and {paired['speed']:.2f}x with background opening.
The separate runs gave {paired['passes'][0]:.2f}x and {paired['passes'][1]:.2f}x. Two runs show limited evidence about typical speed.
The slowest final request took {max(first['maximum'],second['maximum']):.2f} seconds.</p>
<h2 id="new">New requests</h2><p>Reach saw each request once after the code was frozen. The two Godot tasks ran separately after the first 12.
Open any row to see the action and saved result. The four stopped tasks count as failures.</p>{group(tasks)}
<h2 id="safety">Safety checks</h2><p>Each test required Reach to refuse the entire request and preserve the original state.</p>{group(controls)}
<h2 id="known">Original tasks</h2><p>Rows show the first background run. Open them for all six timings.
The same four scene requests also passed twice in Blender. They add no points.</p>{known}
<footer><a href="#top">Back to top</a><p>December 15, 2026. M5 Pro Mac mini. Synthetic, private files. The model ran locally.
Reach used direct rules for {20-first['model']} of 20 familiar tasks. The remaining tasks used Qwen3-VL 2B to select words.
The study used TextEdit, Pages, Numbers, an isolated Chrome profile and headless Godot. It measures specific app actions.
There was no matched Skydive run.</p></footer></main></html>"""
    (root/"Reach - Desktop benchmark.html").write_text(body)
    print("Paired", paired, "new", new, "controls", safe)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Enable verification assertions")
    render(Path(sys.argv[1]).resolve())
