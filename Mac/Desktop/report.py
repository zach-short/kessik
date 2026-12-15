"""Build an offline report from independently checked run files."""
import base64
from html import escape
import json
from pathlib import Path
from statistics import median
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check import read, summarize
from workload import NAMES

LABELS = {
    "adapted": ("Reach with LoRA", "Qwen3-VL 2B, one plan"),
    "native": ("Reach without LoRA", "Qwen3-VL 2B, one plan"),
    "qwen": ("Qwen3-VL 2B", "Screenshot per action"),
    "tars": ("UI-TARS 1.5 7B", "Screenshot per action"),
    "gta": ("GTA1 7B", "Screenshot per action"),
}
SHORT = ["Move demo", "Reassign", "Status", "Bold", "Italic", "Code", "Review", "Tester", "Studio", "Queue"]


def build(root):
    data = {key: read(root, key) for key in LABELS}
    stats = {k: summarize(v) for k, v in data.items()}
    training = json.loads((root / "adapted/training.json").read_text())
    pairs = [i for i in range(len(NAMES)) if all(r["tasks"][i]["passed"]
             for key in ("adapted", "qwen") for r in data[key])]
    times = [median(run["tasks"][i]["seconds"] for run in data[key] for i in pairs)
             for key in ("qwen", "adapted")] if pairs else []
    matched = (f"Reach with LoRA and Qwen using screenshots shared {len(pairs)} successes in each run. On those tasks, "
               f"the median fell from {times[0]*1000:,.0f} ms to {times[1]*1000:,.0f} ms.") if times else "No common wins."
    table = ""
    for key, (title, path) in LABELS.items():
        s = stats[key]
        marks = ""
        for i in range(len(NAMES)):
            count = sum(r["tasks"][i]["passed"] for r in data[key])
            marks += f'<td><a class="t{count}" href="#t{i}" title="{SHORT[i]} passed {count} of 2">{count}</a></td>'
        table += f"""<tr><th>{title}<small>{path}</small></th>{marks}
        <td>{s['completed'][0]} of 10</td><td>{s['completed'][1]} of 10</td>
        <td>{s['success_ms'] or 'n/a'}</td><td>{s['elapsed']:.2f}</td></tr>"""
    evidence = ""
    for i, name in enumerate(NAMES):
        trial = data["adapted"][0]["tasks"][i]
        artifact = root / "adapted/adapted" / name
        image = (artifact / f"{len(trial['steps'])}.png").read_bytes()
        image = base64.b64encode(image).decode()
        details = ""
        for key, (title, _) in LABELS.items():
            tasks = [r["tasks"][i] for r in data[key]]
            values = "".join(f'<td>{"Pass" if t["passed"] else "Fail"} {t["seconds"]*1000:,.0f}</td>' for t in tasks)
            details += f"<tr><th>{title}</th>{values}</tr>"
        plan = escape(trial["plan"]["answer"])
        reason = escape(trial.get("stop", "verified file" if trial["passed"] else "wrong file contents"))
        evidence += f"""<details id="t{i}"><summary><em>{i+1:02d}</em>{escape(trial['goal'])}</summary>
        <div class="split"><div><small>Reach with LoRA / First run</small><h3>{plan}</h3><p>{reason.capitalize()}</p>
        <table><thead><tr><th>System</th><td>Run 1, ms</td><td>Run 2, ms</td></tr></thead>{details}</table></div>
        <img alt="First run final test window" src="data:image/png;base64,{image}"></div></details>"""
    lead = stats["adapted"]
    html = f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
<title>Kessik Reach | Local desktop test</title>
<style>
*{{box-sizing:border-box}}body{{margin:0;color:#ecf2fd;background:#10141b;font:16px/1.5 -apple-system,BlinkMacSystemFont,sans-serif;
font-variant-numeric:tabular-nums}}main{{max-width:1240px;margin:auto;padding:30px 5% 80px}}header,.row,.split{{display:flex;gap:16px}}
header{{justify-content:space-between;align-items:center;flex-wrap:wrap;border-bottom:1px solid #34424f;padding:0 0 20px}}
header b{{font-size:21px}}header span,em,small{{font:12px/1.45 Menlo,monospace;color:#a9b9d2}}header b:before{{content:"";display:inline-block;
width:12px;height:12px;border:3px solid #63e0bc;border-radius:50%;margin-right:12px;vertical-align:-1px}}
h1{{font-size:clamp(32px,5vw,58px);letter-spacing:-.045em;line-height:1.07;margin:46px 0 12px}}
p{{color:#bccbdc;max-width:82ch;margin:8px 0 22px}}h2{{font-size:23px;margin:36px 0 12px;letter-spacing:-.02em}}
.card{{flex:1;background:#1b2331;padding:18px 22px;border-radius:12px}}.card strong{{display:block;font-size:40px;
letter-spacing:-.035em;color:#80edce}}.card small,th small{{display:block}}section{{overflow-x:auto}}
table{{border-collapse:collapse;width:100%;white-space:nowrap;text-align:right;font-size:14px}}
th{{text-align:left;font-weight:600}}th,td{{border-bottom:1px solid #2d394b;padding:11px 6px}}
thead{{color:#b8c9de;font-size:12px}}thead td,thead th{{text-align:center}}thead th:first-child{{text-align:left}}
section td{{text-align:center}}td a{{display:block;padding:5px 2px;border-radius:5px;text-decoration:none;font-weight:600}}
.t0{{background:#452d35;color:#ffb1a7}}.t1{{background:#5a492b;color:#ffe3a3}}.t2{{background:#193f3c;color:#79eac7}}
a:hover{{outline:2px solid currentColor}}details{{border-bottom:1px solid #34424f;padding:13px 0}}
summary{{cursor:pointer}}em{{padding:0 15px 0 6px}}.split{{padding:20px 0;align-items:flex-start;justify-content:space-between}}
.split div{{overflow:auto;flex:1}}img{{width:50%;border-radius:6px}}h3{{font:16px Menlo,monospace;color:#88ebd0}}
@media(max-width:760px){{.row,.split{{flex-direction:column}}.split div,img{{width:100%}}.card strong{{font-size:32px}}}}
</style><main><header><b>Kessik Reach</b><span>MAC MINI &nbsp; / &nbsp; LOCAL INFERENCE &nbsp; / &nbsp; TWO RUNS</span></header>
<h1>What did Reach finish?</h1>
<p>Six document edits in ReText. Four annotations in Labelme. Each task starts with a copy of the same checklist.
The score depends on the saved file.</p>
<div class="row">
<div class="card"><small>REACH WITH LORA</small><strong>{sum(lead['completed'])} / 20</strong>Tasks passed across two runs</div>
<div class="card"><small>SUCCESSFUL ATTEMPTS</small><strong>{lead['success_ms'] or 'n/a'} ms</strong>Median with the model ready</div>
<div class="card"><small>SHARED TASKS VS SCREENSHOTS</small><strong>{f'{times[0]/times[1]:.1f}x' if times else 'n/a'}</strong>Ratio of median times</div>
</div><p>{matched} Both methods use the same Qwen base model. The comparison includes both the adapter and the change in execution.</p>
<h2>Which tasks worked twice?</h2>
<section><table><thead><tr><th>Method</th><td colspan="6">ReText</td><td colspan="4">Labelme</td><td colspan="2">Tasks passed</td><td>Median</td><td>Total</td></tr>
<tr><th>Passes out of two</th>{''.join(f'<td>{x}</td>' for x in SHORT)}<td>Run 1</td><td>Run 2</td><td>Pass, ms</td><td>All, s</td></tr></thead>{table}</table></section>
<p>Select a score for the requests, times and final windows. Totals include failed attempts. Early stops can reduce total time.</p>
<h2>Inspect the saved work</h2>{evidence}
<h2>What the test measures</h2>
<p>The three screenshot methods get one instruction for each control. Reach gets the whole request and the document text.
It uses the editor controls and Apple Vision to find the target. All five methods operate the same offscreen desktop apps.</p>
<p>The timer includes observation, inference, app events and file checks. It excludes app launch, fixture setup, model loading and warmup.
The median model load for Reach with LoRA was {median(r["load"] for r in data["adapted"]):.2f} seconds.</p>
<p>The mini trained {training["parameters"]:,} additional weights on {len(training["examples"])} separate examples.
The base model checksum stayed the same. The tasks cover one synthetic document. The results cannot establish performance on other apps or parity with Skydive.</p>
</main><script>for(const a of document.querySelectorAll("td a"))a.onclick=()=>document.querySelector(a.hash).open=true</script></html>"""
    (root / "Kessik Reach.html").write_text(html)


if __name__ == "__main__":
    build(Path(sys.argv[1]))
