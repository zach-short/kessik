"""Reach app study. Only the final grader sees the answer key."""
import hashlib
import json
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from intent import plan, Refusal
from regression import require_offline
from run import child_process, exchange, send
from transfer import APPLE, FONTS, bookmarks, godot, score


def decide(app, worker, folder, goal, observed):
    choices = []

    def choose(question, context):
        if len(choices) >= 4:
            raise Refusal("Too many indirect edits")
        start = time.perf_counter()
        send(worker, {"goal": question, "document": context, "topic": app == "Chrome"})
        result = exchange(worker, "RESULT ")
        choices.append(dict(**result, elapsed=time.perf_counter() - start))
        word = result["answer"].strip()
        if not re.fullmatch("[a-zA-Z]+", word) or word.lower() == "stop":
            raise Refusal("No clear selection")
        return word

    start = time.perf_counter()
    data = dict(goal=goal, observed=observed, choices=choices)
    try:
        edits = plan(app, goal, observed, choose)
    except Refusal as exc:
        data["stop"] = str(exc)
        edits = []
    data.update(decision_seconds=time.perf_counter() - start,
                model_seconds=sum(item["elapsed"] for item in choices),
                answer=" + ".join(edit.command() for edit in edits) or "stop",
                route="local model" if choices else "direct", edits=[e.record() for e in edits])
    (folder/"decision.json").write_text(json.dumps(data, indent=2))
    return data, edits


def predict(snapshot, edits, app):
    if not edits:
        return "stop"
    text, attr = snapshot.rsplit("\n##", 1)
    words = list(re.finditer("[A-Za-z]+", text))
    fonts = attr.split("|") if attr else []
    if app == "Numbers":
        if len(text.splitlines()) != 3 or any(len(row.split("\t")) != 3 for row in text.splitlines()):
            raise ValueError("This study has a three by three Numbers fixture")
    elif len(words) != len(fonts):
        raise ValueError("The app and the driver disagree on word positions")
    steps = []
    for edit in sorted(edits, key=lambda e: -e.index):
        match = words[edit.index - 1]
        if match.group() != edit.old:
            raise ValueError("Unexpected target")
        if edit.verb == "replace":
            text = text[:match.start()] + edit.new + text[match.end():]
        else:
            fonts[edit.index-1] = FONTS[edit.verb]
        steps.append(f"{edit.index}|{edit.new}|{FONTS.get(edit.verb, '')}")
    return ";".join(steps) + "##PLAN##" + text + "\n##" + "|".join(fonts)


class AppleSession:
    """One serial local driver. Each task has a fresh directory and document."""
    def __init__(self, root):
        self.root = root
        self.driver = None
        self.sequence = 0

    def __enter__(self):
        return self

    def __exit__(self, exc, value, traceback):
        if self.driver is not None and self.driver.poll() is None:
            self.submit("done")
            if self.driver.wait(timeout=55) and exc is None:
                raise RuntimeError("Apple session failed")

    def submit(self, ticket):
        self.sequence += 1
        staged = self.root/"request.tmp"
        staged.write_text(ticket)
        staged.rename(self.root/f"request-{self.sequence}")

    def request(self, app, dest):
        if (dest.parent.parent != self.root or not re.fullmatch("[A-Za-z0-9-]+", dest.parent.name)
                or not re.fullmatch(r"Reach-[0-9a-f]{12}\." + APPLE[app], dest.name)
                or dest.resolve() != dest or not dest.exists()):
            raise ValueError("Invalid synthetic document")
        if self.driver is None:
            self.driver = subprocess.Popen(["/usr/bin/osascript", self.root.parent/"session.scpt", self.root],
                                           stdout=subprocess.DEVNULL)
        self.submit("\t".join([app, dest.parent.name, dest.name]))

    def wait(self, path, timeout):
        deadline = time.perf_counter() + timeout
        while time.perf_counter() < deadline:
            if path.is_file():
                return path.read_text()
            if self.driver.poll() is not None:
                break
            time.sleep(0.003)
        raise RuntimeError("No app observation" if path.name == "observed.txt" else "No saved result")


def apple(worker, folder, goal, initial, app, scripts, session):
    dest = folder / ("Reach-" + secrets.token_hex(6) + "." + APPLE[app])
    if app == "TextEdit":
        subprocess.run(["/usr/bin/textutil", "-convert", "rtf", "-format", "txt", "-stdin", "-output", dest],
                       input=initial, text=True, check=True)
    else:
        subprocess.check_output(["/usr/bin/osascript", scripts/"apple.scpt", app, "create", dest,
                                 initial, "", "0", "", ""], text=True, timeout=45)
    start = time.perf_counter()
    (folder/"commands.txt").write_text("waiting")
    session.request(app, dest)
    raw = session.wait(folder/"observed.txt", 30)
    snapshot = raw.removesuffix("\nREADY")
    text, attr = snapshot.rsplit("\n##", 1)
    read_time = time.perf_counter() - start
    payload = "stop"
    try:
        if not raw.endswith("\nREADY") or text.rstrip("\n") != initial:
            raise ValueError("Unexpected initial text")
        data, edits = decide(app, worker, folder, goal, text)
        payload = predict(snapshot, edits, app)
    finally:
        staged = folder/"commands.tmp"
        staged.write_text(payload)
        staged.rename(folder/"commands.txt")
    sent = time.perf_counter()
    output = session.wait(folder/"result.txt", 45)
    after, formats = output.rsplit("\n##", 1)
    end = time.perf_counter()
    data.update(seconds=end-start, original=text, after=after, read_seconds=read_time, commit_seconds=end-sent,
                original_fonts=attr.split("|") if attr else [], fonts=formats.split("|") if formats else [],
                intact=dest.is_file() or dest.is_dir())
    return data


def compound_score(data, case):
    # Compound cases supply literal expected end states, independent of the actor's plan.
    fonts = list(data.get("original_fonts", []))
    for position, style in case.get("fonts", {}).items():
        fonts[int(position)-1] = style
    return (bool(data.get("stop")) == case.get("refuse", False) and data["intact"]
            and data["after"] == case["after"] and data.get("fonts", []) == fonts and data["seconds"] <= 30)


def main():
    prior, folder, cases = [Path(p).resolve() for p in sys.argv[1:4]]
    apps = set(sys.argv[4:])
    apple_only = apps == set(APPLE)
    if not apple_only and apps not in ({"Chrome"}, {"Godot"}):
        raise ValueError("Run the three Apple apps together, Chrome or Godot separately")
    model = Path.home()/"Services/kessik-local/vision/models"
    args = [sys.executable, "-IB", HERE/"select_word.py", model]
    if apple_only:
        def deny_sockets(event, params):
            if event.startswith("socket."):
                raise PermissionError("Only local Apple Events allowed")
        sys.addaudithook(deny_sockets)
        args = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)",
                sys.executable, "-IB", HERE/"offline.py", *args]
    else:
        require_offline()
    train = json.loads((prior/"adapted/training.json").read_text())["examples"]
    tasks = json.loads(cases.read_text())
    assert not {t["goal"] for t in tasks} & {r[0] for r in train}
    assert not {t["document"] for t in tasks} & {r[1] for r in train}
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    print("Cases", hashlib.sha256(cases.read_bytes()).hexdigest(), flush=True)
    with child_process(args) as worker, AppleSession(folder) as session:
        print(exchange(worker, "RESULT "), flush=True)
        send(worker, {"goal": "What fruit is mentioned?", "document": "One orange."})
        print(exchange(worker, "RESULT "), flush=True)
        for case in tasks:
            app = case["app"].replace("Blender", "Godot")
            if app not in apps:
                continue
            name = case["id"].replace("Blender", "Godot")
            if not re.fullmatch(r"[A-Za-z0-9-]+", name):
                raise ValueError("Invalid case ID")
            out = folder/name
            out.mkdir(mode=0o700)
            action = worker, out, case["goal"], case["document"]
            start = time.perf_counter()
            if app in APPLE:
                data = apple(*action, app, folder.parent, session)
            else:
                perform = bookmarks if app == "Chrome" else godot
                data = perform(*action, resolve=lambda *args: decide(app, *args))
            data["wall_seconds"] = time.perf_counter() - start
            data["passed"] = score(data, case["expected"]) if "expected" in case else compound_score(data, case)
            (out/"outcome.json").write_text(json.dumps(data, indent=2) + "\n")
            print(name, data["answer"], data["passed"], round(data["seconds"], 3),
                  round(data.get("read_seconds", 0), 3), round(data.get("commit_seconds", 0), 3), flush=True)
        worker.stdin.close()
        if worker.wait():
            raise RuntimeError("Local model failed")


if __name__ == "__main__":
    main()
