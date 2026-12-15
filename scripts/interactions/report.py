"""Build a local evidence index. The XCTest result remains authoritative."""
import hashlib
import html
import json
from pathlib import Path
import re
import sys
from urllib.parse import quote

escape = html.escape


def link(file, label):
    return f'<a href="{quote(file.name)}">{escape(label)}</a>'


def changes(steps):
    """Explain changes to observed jobs without deriving the XCTest verdict."""
    previous = None
    for step in steps:
        try:
            state = json.loads(step[step.index('] {') + 2:])
        except ValueError:
            yield "UNVERIFIED state in " + step[:48]
            continue
        if "inventory" not in state:
            continue
        current = set(state["inventory"])
        if previous is not None and previous != current:
            yield "Job list changed at " + step.split()[1]
            for job in sorted(previous - current):
                yield "Removed " + job
            for job in sorted(current - previous):
                yield "Added " + job
        previous = current


def index(folder):
    log = folder / "log"
    lines = log.read_text(errors="replace").splitlines()
    cases = {}
    current = None
    for line in lines:
        start = re.search(r"Test Case '-\[([^\]]+)\]' started", line)
        if start:
            current = start[1]
            cases[current] = {"status": "incomplete", "trace": [], "issues": [], "images": []}
        if current is None:
            continue
        case = cases[current]
        if line.startswith(("DESK ", "CONFIRM ", "longChat bubble=", "FOUR_SCREEN ", "LIST_REVIEW ")):
            case["trace"].append(line)
        if " error: " in line:
            case["issues"].append(line.split(" error: ", 1)[1])
        end = re.search(r"Test Case '-\[([^\]]+)\]' (passed|failed|skipped) \(([0-9.]+) seconds\)", line)
        if end and end[1] == current:
            case.update(status=end[2], seconds=float(end[3]))
            current = None
    images = sorted(folder.glob("*.png"), key=lambda path: path.stat().st_mtime_ns)
    files = [log] + images + sorted(folder.glob("*.txt"))
    hashes = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    for key, case in cases.items():
        case["images"] = [p.name for p in images if key.split(".")[-1] + "]" in p.name]
        if "FourScreenTests testSelectedScreensRepeat" in key:
            case["images"] = sorted(p.name for p in images if p.name.startswith("four-"))
        if "ZZChatEndTests " in key:
            case["images"] = [p.name for p in images if p.name == "last-message.png"]
        if "DeskInteractionTests " in key:
            steps = [s for s in case["trace"] if s.startswith("DESK ") and not s.startswith("DESK pixels ")]
            case["changes"] = list(changes(steps))
            complete = bool(steps) and len(steps) == len(case["images"])
            for name in case["images"]:
                picture = folder / name
                complete &= picture.with_suffix(".txt").exists() and picture.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
            if not complete:
                case["issues"].append("UNVERIFIED screenshot or tree missing. Check the result bundle.")
        if case["status"] in ("incomplete", "skipped"):
            case["issues"].append("UNVERIFIED execution")
    doc = ['''<!doctype html><meta charset="utf-8"><title>Home interaction evidence</title>
<style>
body{font:16px system-ui;max-width:1080px;margin:3em auto;padding:0 1em;color:#18242a}
section{border-top:1px solid #ccd6da;margin:2em 0}h2{font-size:1.1em}
aside{display:flex;gap:12px;overflow:auto}figure{margin:0;min-width:216px}
img{width:216px}pre{white-space:pre-wrap;overflow-wrap:anywhere}
strong{display:block;color:#932d10}a{color:#075873}small{color:#495962}
</style><h1>Home interaction evidence</h1>''', link(log, "Run log"),
           ' &middot; <a href="observations.json">Trace and hashes</a>']
    if not cases or not any("** TEST " in line for line in lines):
        doc.append("<strong>UNVERIFIED run. Inspect the log.</strong>")
    for key, case in sorted(cases.items(), key=lambda item: not item[1]["issues"]):
        doc.append(f'<section><h2>{escape(key.split(".")[-1])}</h2>')
        doc.append(f'<small>XCTest {case["status"]} &middot; {case.get("seconds", "?")} s</small>')
        for issue in case["issues"]:
            doc.append(f"<strong>{escape(issue)}</strong>")
        for change in case.get("changes", []):
            doc.append(f"<p>{escape(change)}</p>")
        doc.append("<aside>")
        for name in case["images"]:
            picture = folder / name
            label = picture.stem.split("]-")[-1]
            doc.append(f'<figure><a href="{quote(name)}"><img loading="lazy" alt="{escape(label)}" src="{quote(name)}"></a>')
            tree = picture.with_suffix(".txt")
            caption = link(tree, label) if tree.exists() else escape(label)
            doc.append("<figcaption>" + caption + "</figcaption></figure>")
        doc.append("</aside><details><summary>Observations</summary><pre>")
        doc.append(escape("\n".join(case["trace"])) + "</pre></details></section>")
    (folder / "observations.json").write_text(json.dumps({"cases": cases, "sha256": hashes}, indent=2))
    (folder / "index.html").write_text("\n".join(doc))
    print(folder / "index.html")


if __name__ == "__main__":
    for path in sys.argv[1:]:
        index(Path(path))
