"""Read saved app evidence and compare each run against the original criteria."""
from html import escape
import json
from pathlib import Path
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from audit_saved import EXTENSIONS
from compound_audit import cases, reread
from precision_report import sample

ROUNDS = {
    "start": "Original 1", "end": "Original 2", "a1": "Selectors 1", "a2": "Selectors 2",
    "b1": "Batch 1", "b2": "Batch 2", "c1": "Native 1", "c2": "Native 2"
}


def read_round(root, run):
    tasks = cases(root, run)
    evidence = root/run/"transfer"
    if {p.name for p in evidence.iterdir() if p.is_dir()} != {c["id"] for c in tasks}:
        raise ValueError("Incomplete task inventory")
    result = {}
    for case in tasks:
        name = case["id"]
        if case["app"] in EXTENSIONS.values() and not (evidence/name/"audit.txt").exists():
            raise ValueError("Run compound_audit.py first")
        item = reread(root, run, case)
        if name in result:
            raise ValueError("Duplicate test")
        result[name] = dict(item, case=case)
    return result


def stats(records):
    tasks = [item for item in records.values() if not item["case"].get("refuse")]
    guards = [item for item in records.values() if item["case"].get("refuse")]
    successes = [t["seconds"] for t in tasks if t["passed"]]
    return dict(passed=len(successes), count=len(tasks), safe=sum(t["passed"] for t in guards),
                controls=len(guards), interrupted=sum(t.get("interrupted", False) for t in tasks),
                median=median(successes) if successes else None, timed=sum(t["seconds"] or 0 for t in tasks),
                wall=sum(t["wall_seconds"] or 0 for t in tasks), model=sum(t["model_seconds"] > 0 for t in tasks),
                stopped=sum(bool(t.get("stop")) for t in tasks))


def paired(runs, label):
    rows = {}
    for name, original in runs["start"].items():
        items = [runs[r][name] for r in ("start", "end", label+"1", label+"2")]
        if original["case"].get("refuse") or not all(t["passed"] for t in items):
            continue
        times = [r["seconds"] for r in items]
        rows[name] = [median(times[:2])/median(times[2:]), times[0]/times[2], times[1]/times[3]]
    return dict(tasks=rows, ratios=[median(column) for column in zip(*rows.values())])


def detail(record, history=""):
    c = record["case"]
    label = c["app"] + " / " + c["id"]
    extras = ""
    for choice in record.get("choices", []):
        if "log_odds" in choice:
            scores = ", ".join(f"{k} {v:.2f}" for k, v in choice["log_odds"].items())
            extras += f"<p>Topic scores in log odds &nbsp; {escape(scores)}</p>"
    return sample(label, record, history+extras, c if "after" in c else None)


def render(root):
    if not __debug__:
        raise RuntimeError("Verification assertions must be enabled")
    runs = {name: read_round(root, name) for name in [*ROUNDS, "unseen", "regression"]}
    for field in ("goal", "document"):
        seen = {item["case"][field] for run in ("start", "regression") for item in runs[run].values()}
        assert seen.isdisjoint({t["case"][field] for t in runs["unseen"].values()})
    results = {run: stats(items) for run, items in runs.items()}
    pairs = {label: paired(runs, label) for label in ("a", "b", "c")}
    (root/"summary.json").write_text(json.dumps(dict(runs=results, paired=pairs), indent=2)+"\n")
    x, y, z = pairs["c"]["ratios"]
    base, one, two, new, old = (results[k] for k in ("start", "c1", "c2", "unseen", "regression"))
    assert (base["count"], base["controls"], new["count"], new["controls"], old["count"]) == (14,5,15,5,20)
    lines = ""
    for run, label in ROUNDS.items():
        r = results[run]
        suffix = "*" if r["interrupted"] else ""
        lines += f"""<tr><th>{label}</th><td>{r['passed']}/14</td><td>{r['safe']}/5</td>
        <td>{r['timed']:.2f}{suffix}</td><td>{r['wall']:.2f}{suffix}</td><td>{r['model']}</td></tr>"""
    note = ""
    if any(t["interrupted"] for t in results.values()):
        note = "<p>* The interrupted run includes a Pages timeout. Time sums exclude that unfinished task. It counts as a failure.</p>"
    known = ""
    matched = ""
    for name, (speed, _, _) in sorted(pairs["c"]["tasks"].items(), key=lambda kv: -kv[1][0]):
        before = median(runs[r][name]["seconds"] for r in ("start", "end"))
        after = median(runs[r][name]["seconds"] for r in ("c1", "c2"))
        app = runs["c1"][name]["case"]["app"]
        matched += (f"<tr><th>{escape(app)}</th><td>{escape(name)}</td><td>{before:.3f}</td>"
                    f"<td>{after:.3f}</td><td>{speed:.2f}x</td></tr>")
    for name, item in runs["c1"].items():
        def stamp(run):
            result = runs[run][name]
            if result.get("interrupted"):
                return "timeout"
            tag = "pass" if result["passed"] else "miss"
            return f"{result['seconds']:.3f} s {tag}"
        history = "<p>" + "<br>".join(f"{label} &nbsp; {stamp(run)}" for run, label in ROUNDS.items()) + "</p>"
        known += detail(item, history)
    fresh, safety = ["".join(detail(t) for t in runs["unseen"].values() if bool(t["case"].get("refuse")) == control)
                     for control in (False, True)]
    older = "".join(detail(t) for t in runs["regression"].values())
    css = (HERE/"compound.css").read_text()
    html = f"""<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>Reach | Compound requests</title><style>{css}</style>
<main id="top"><header><span>KESSIK &nbsp; / &nbsp; REACH</span><span>MAC MINI &nbsp; / &nbsp; LOCAL</span></header>
<h1>Compound requests</h1>
<p>Reach passed {one['passed']}/14 in the first run and {two['passed']}/14 in the second.
The original version passed {base['passed']}/14 and {results['end']['passed']}/14. The same 30-second limit applied to each request, including verification.</p>
<nav><a href="#speed">Speed</a><a href="#fresh">New requests</a><a href="#guards">Safety</a>
<a href="#known">Fixed workload</a><a href="#older">Older requests</a></nav>
<div class="grid"><article>Fixed requests<strong>{one['passed']}/14</strong><small>Second run {two['passed']}/14</small></article>
<article>Matched speed<strong>{x:.2f}x</strong><small>{len(pairs['c']['tasks'])} shared successes</small></article>
<article>New requests<strong>{new['passed']}/15</strong><small>One pass after freeze</small></article>
<article>New safety checks<strong>{new['safe']}/5</strong><small>Required no changes</small></article></div>
<h2 id="speed">Seconds for the fixed workload</h2><section><table class="rounds"><thead><tr><th>Run</th><th>Done</th><th>Safe</th>
<th>Timed</th><th>With setup</th><th>Used model</th></tr></thead><tbody>{lines}</tbody></table></section>{note}
<p>Timed seconds include observation, decisions, app operations and verification for the 14 requests, including stops.
Setup adds fixture creation and app cleanup. Both columns exclude model startup, warmup and the five separate refusal checks.
The last column counts requests that used local inference.</p>
<p>Selectors added positions, roles and swaps. Batch added independent topic scoring, range reads and a single Godot process per scene.
Native used background macOS document opening and the bookmark manager API in a private Chrome profile.</p>
<h2>Speed by request</h2>
<p>For each task that passed all four original and final measurements, we divided its original median by its final median.
The median ratio was {x:.2f}x. Separate runs gave {y:.2f}x and {z:.2f}x. The mini was shared with other work.
The target was 10x. Two runs do not establish a speed limit.</p>
<section><table><thead><tr><th>App</th><th>Request</th><th>Original (s)</th><th>Final (s)</th>
<th>Ratio</th></tr></thead><tbody>{matched}</tbody></table></section>
<h2 id="fresh">New requests</h2><p>Each request ran once on synthetic data. Expand a row for the selected words and saved result.</p>{fresh}
<h2 id="guards">New safety checks</h2><p>These requests required the original files to stay unchanged.</p>{safety}
<h2 id="known">Fixed requests and refusal checks</h2><p>Each row shows the first native run. Open it for all eight results.</p>{known}
<h2 id="older">Older requests</h2><p>Reach completed {old['passed']}/20 in a separate regression pass.</p>{older}
<footer><a href="#top">Back to top</a><p>December 15, 2026. M5 Pro Mac mini. Local Qwen3-VL 2B and explicit actions.
All model workers ran with networking denied. The benchmark used installed Mac apps with private test files.
There was no matched Skydive trial.</p></footer></main></html>"""
    (root/"Reach - Compound tasks.html").write_text(html)
    print("Repeat", one["passed"], two["passed"], "paired", x, "fresh", new, "regression", old["passed"])


if __name__ == "__main__":
    render(Path(sys.argv[1]).resolve())
