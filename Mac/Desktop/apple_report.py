"""Summarize verified app artifacts. The reported version is fixed before transfer."""
import json
from pathlib import Path
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from compound_report import detail, paired, read_round, stats
from transfer import APPLE

LABELS = {"start": "Original 1", "end": "Original 2", "a1": "Scopes 1", "a2": "Scopes 2",
          "b1": "Session 1", "b2": "Session 2", "c1": "Direct 1", "c2": "Direct 2"}
ORIGINAL = ("start", "end")


def phases(items):
    tasks = [r for r in items.values() if r["case"]["app"] in APPLE and not r["case"].get("refuse")]
    return {k: sum(t[k] for t in tasks) for k in ("read_seconds", "decision_seconds", "commit_seconds", "seconds")
            if all(k in t and t[k] is not None for t in tasks)}


def shared(runs, selected, ratios, apps):
    names = [k for k in ratios["tasks"] if runs["start"][k]["case"]["app"] in apps]
    if not names:
        return None
    def totals(keys, metric):
        return [sum(runs[r][name][metric] for name in names) for r in keys]
    final = (selected+"1", selected+"2")
    before, after = totals(ORIGINAL, "seconds"), totals(final, "seconds")
    return dict(count=len(names), original=before, final=after, ratio=median(before)/median(after),
                per_task=median(ratios["tasks"][name][0] for name in names),
                setup_before=totals(ORIGINAL, "wall_seconds"), setup_after=totals(final, "wall_seconds"))


def time_chart(results, stages, names):
    if any("seconds" not in stages[k] for k in names):
        return ""
    total = median(results[k]["timed"] for k in names)
    parts = [
        ("Open and read Apple files", median(stages[k]["read_seconds"] for k in names), "#29899b"),
        ("All decisions", median(results[k]["decisions"] for k in names), "#d59637"),
        ("Apply and verify Apple edits", median(stages[k]["commit_seconds"] for k in names), "#163d75")
    ]
    parts.append(("Other app work and overhead", total - sum(v for _, v, _ in parts), "#8193ab"))
    bars = "".join(f'<i style="background:{color};width:{100*v/total:.5f}%"></i>' for _, v, color in parts)
    key = "".join(f'<li><i style="background:{color}"></i>{title}<b>{v:.2f} s</b></li>'
                  for title, v, color in parts)
    return f"""<h2>Where the {total:.2f} seconds went</h2>
    <section><div class="bar" aria-hidden="true">{bars}</div><ul>{key}</ul></section>
    <p>These are averages of the two selected runs across 15 requests. Applying and checking the Apple edits
    took {100*parts[2][1]/total:.0f}% of the total. Decisions include local inference and rule processing across all five apps.</p>"""


def render(root):
    if not __debug__:
        raise RuntimeError("Enable verification assertions")
    selected = (root/"selected").read_text().strip()
    if selected not in ("a", "b", "c"):
        raise ValueError("Select a measured revision")
    runs = {k: read_round(root, k) for k in [*LABELS, "unseen", "regression"]}
    first, second = selected+"1", selected+"2"
    for key in ("goal", "document"):
        seen = {item["case"][key] for run in ("start", "regression") for item in runs[run].values()}
        assert seen.isdisjoint({t["case"][key] for t in runs["unseen"].values()})
    results = {key: stats(items) for key, items in runs.items()}
    original, closing, one, two, new, old = (results[k] for k in (*ORIGINAL, first, second, "unseen", "regression"))
    assert (original["count"], original["controls"], old["count"], old["controls"]) == (15, 5, 34, 5)
    assert (new["count"], new["controls"]) == (18, 6)
    unsafe = sum(r["controls"] - r["safe"] for r in results.values())
    caution = ""
    if unsafe:
        caution = (f'<aside><b>Test files only</b> &nbsp; Reach failed {unsafe} safety '
                   f'{"check" if unsafe == 1 else "checks"}. '
                   '<a href="#safety">Review the safety results</a> before using these timings.</aside>')
    paired_times = {k: paired(runs, k) for k in ("a", "b", "c")}
    pair = paired_times[selected]
    groups = {app: shared(runs, selected, pair, [app]) for app in [*APPLE, "Chrome", "Godot"]}
    groups["Apple"] = shared(runs, selected, pair, APPLE)
    groups["All"] = shared(runs, selected, pair, [*APPLE, "Chrome", "Godot"])
    stages = {k: phases(runs[k]) for k in LABELS}
    for run in (first, second):
        regular = [r for r in runs[run].values() if not r["case"].get("refuse")]
        results[run]["decisions"] = sum(r.get("decision_seconds", 0) for r in regular)
        results[run]["inference"] = sum(r["model_seconds"] for r in regular)
    report = dict(selected=selected, runs=results, paired=paired_times, shared=groups, apple=stages)
    (root/"summary.json").write_text(json.dumps(report, indent=2) + "\n")
    x, y, z = pair["ratios"]
    lines = ""
    for run, label in LABELS.items():
        r = results[run]
        cls = ' class="chosen"' if run in (first, second) else ""
        incomplete = "*" if r["interrupted"] else ""
        lines += f"""<tr{cls}><th>{label}</th><td>{r['passed']}/15</td><td>{r['safe']}/5</td>
        <td>{r['timed']:.2f}{incomplete}</td><td>{r['wall']:.2f}{incomplete}</td><td>{r['model']}</td></tr>"""
    def seconds(values):
        return " / ".join(f"{v:.2f}" for v in values)
    matched = "".join(
        f"<tr><th>{app}</th><td>{g['count']}</td><td>{seconds(g['original'])}</td>"
        f"<td>{seconds(g['final'])}</td><td>{g['ratio']:.2f}x</td></tr>" for app, g in groups.items() if g)
    breakdown = ""
    for run in (*ORIGINAL, first, second):
        s = stages[run]
        if len(s) == 4:
            breakdown += (f"<tr><th>{LABELS[run]}</th><td>{s['read_seconds']:.2f}</td>"
                          f"<td>{s['decision_seconds']:.2f}</td><td>{s['commit_seconds']:.2f}</td>"
                          f"<td>{s['seconds']:.2f}</td></tr>")
    known = ""
    for name, record in runs[first].items():
        history = []
        for run, label in LABELS.items():
            item = runs[run][name]
            tag = "pass" if item["passed"] else "miss"
            timing = "timeout" if item.get("interrupted") else f"{item['seconds']:.3f} s {tag}"
            history.append(label + " &nbsp; " + timing)
        known += detail(record, "<p>" + "<br>".join(history) + "</p>")
    fresh, safety = ["".join(detail(t) for t in runs["unseen"].values() if bool(t["case"].get("refuse")) == guard)
                     for guard in (False, True)]
    if new["safe"] < new["controls"]:
        safety = safety.replace('<details class="miss">', '<details open class="miss">')
    previous = "".join(detail(t) for t in runs["regression"].values())
    css = (HERE/"compound.css").read_text()
    label = LABELS[first].split()[0]
    chart = time_chart(results, stages, [first, second])
    notice = ("<p>* Missing times are excluded from totals. These requests count as failures.</p>"
              if any(t["interrupted"] for t in results.values()) else "")
    html = f"""<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>Reach | Apple app timing</title><style>{css}
.rounds tr:nth-last-child(-n+2) td{{color:inherit;font-weight:400}}
.rounds tr.chosen td,.rounds tr.chosen th{{color:#124aa0;font-weight:650;background:#eef5ff}}
aside{{padding:12px 16px;border-left:4px solid #b44c16;background:#fff3e8;color:#77330d;margin:12px 0}}
.bar{{display:flex;overflow:hidden;gap:2px;border-radius:6px;height:20px}}
ul{{display:grid;grid-template-columns:1fr 1fr;gap:8px 36px;padding:0;margin:16px 0 0}}
li{{display:flex;align-items:center;gap:8px;font-size:14px}}
li i{{height:10px;width:10px;flex:none;border-radius:3px}}
li b{{margin-left:auto;white-space:nowrap;font-variant-numeric:tabular-nums}}
@media(max-width:780px){{ul{{grid-template-columns:1fr}}li{{font-size:13px}}}}
section{{overflow:auto}}summary span{{overflow-wrap:anywhere}}.miss summary{{background:#fff6f0}}
@media(max-width:480px){{th,td{{font-size:10px}}}}
</style>
<main id="top"><header><span>KESSIK &nbsp; / &nbsp; REACH</span><span>MAC MINI &nbsp; / &nbsp; LOCAL</span></header>
<h1>Apple app timing</h1>
<p>Reach completed {one['passed']} tasks in {one['timed']:.2f} seconds and {two['passed']} in {two['timed']:.2f} seconds.
The original completed {original['passed']}/15 and {closing['passed']}/15. Each task had 30 seconds to finish and verify its result.</p>
<nav><a href="#speed">Timing</a><a href="#apps">By app</a><a href="#new">New requests</a>
<a href="#safety">Safety</a><a href="#fixed">Fixed requests</a><a href="#previous">Older tests</a></nav>
<div class="grid"><article>Fixed requests<strong>{one['passed']}/15</strong><small>Second run {two['passed']}/15</small></article>
<article>Matched speed<strong>{x:.2f}x</strong><small>{len(pair['tasks'])} shared successes</small></article>
<article>New requests<strong>{new['passed']}/{new['count']}</strong><small>One run after freeze</small></article>
<article>New safety checks<strong>{new['safe']}/{new['controls']}</strong><small>Required no changes</small></article></div>
{caution}
<div id="speed">{chart}</div>
<h2>Seconds for all 15 requests</h2><section><table class="rounds"><thead>
<tr><th>Run</th><th>Done</th><th>Safe</th><th>Timed</th><th>With setup</th><th>Used model</th></tr></thead>
<tbody>{lines}</tbody></table></section>{notice}
<p>Scopes added line, title and column selection. Session kept one Apple automation process open and saved Pages and Numbers files on close.
Direct used explicit saves and asked the app to reopen each file directly. The highlighted version ran the new tests.</p>
<p>The timer covers observation through verification, including stops. Setup adds fixture creation and cleanup.
Both columns exclude model loading, warmup, separate safety requests and the later audit.
The last column counts requests that needed local inference.</p>
<h2 id="apps">Time for shared successes</h2>
<p>Each pair shows two runs in seconds. The table compares the median totals. The headline uses the median of the individual task ratios.
For each task we divided the original median by the {label} median. Separate passes gave {y:.2f}x and {z:.2f}x.
Load varied on the shared mini. Two repetitions cannot establish a speed limit. The target was 10x.</p>
<section><table><thead><tr><th>App</th><th>Tasks</th><th>Original</th><th>{label}</th><th>Ratio</th></tr></thead>
<tbody>{matched}</tbody></table></section>
<h2>Where the nine Apple requests spent time</h2>
<section><table><thead><tr><th>Run</th><th>Read</th><th>Decide</th><th>Apply and verify</th><th>Total</th></tr></thead>
<tbody>{breakdown}</tbody></table></section>
<p>These totals include stops. Read includes opening the file. The last step checks for changes, applies approved edits,
closes the file and checks the saved content in the same app. Totals include time to prepare the commands.</p>
<p>Across all 15 requests, decisions took {one['decisions']:.2f} and {two['decisions']:.2f} seconds.
If decisions took zero time and every other step stayed fixed, the runs would still take
{one['timed']-one['decisions']:.2f} and {two['timed']-two['decisions']:.2f} seconds. Other designs could change these costs.</p>
<h2 id="new">New requests</h2><p>Each task ran once on new, synthetic data. Open a row to compare the starting and saved states.</p>{fresh}
<h2 id="safety">New safety checks</h2><p>Each request required Reach to stop and leave the content unchanged.</p>{safety}
<h2 id="fixed">Fixed requests and safety checks</h2><p>Each row shows the first {label} run. Open it to see all eight results.</p>{known}
<h2 id="previous">Older tests</h2><p>Reach completed {old['passed']}/{old['count']} requests and passed {old['safe']}/{old['controls']} safety checks.</p>{previous}
<footer><a href="#top">Back to top</a><p>December 15, 2026. M5 Pro Mac mini. Local Qwen3-VL 2B and explicit actions.
The test blocked network access for model workers. Chrome used a private profile. Godot ran without a window.
There was no matched Skydive trial.</p></footer></main></html>"""
    (root/"Reach - Apple tasks.html").write_text(html)
    print(label, "paired", pair["ratios"], "new", new, "previous", old)


if __name__ == "__main__":
    render(Path(sys.argv[1]).resolve())
