"""Run the sealed set on real apps with local inputs. No reference output enters the actor."""
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from native import parse
from regression import require_offline
from run import child_process, exchange, send, warmup

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
BLENDER = "/Applications/Blender.app/Contents/MacOS/Blender"
FONTS = {"bold": "Helvetica-Bold", "italic": "Helvetica-Oblique", "code": "Menlo-Regular"}
APPLE = {"TextEdit": "rtf", "Pages": "pages", "Numbers": "numbers"}


def operand(command, text):
    if not command:
        return None
    verb, old, new = command
    terms = list(re.finditer(r"[A-Za-z]+", text))
    matches = [i for i, m in enumerate(terms) if m.group() == old]
    if len(matches) != 1 or verb not in {*FONTS, "replace"} or new == old:
        return None
    return matches[0], terms[matches[0]]


def proposal(worker, out, goal, document):
    # An interrupted app test may resume with its original answer, never another guess.
    record = out / "decision.json"
    if record.exists():
        result = json.loads(record.read_text())
        assert (result["goal"], result["observed"]) == (goal, document)
        result["resumed"] = True
    else:
        now = time.perf_counter()
        send(worker, dict(goal=goal, document=document))
        result = exchange(worker, "RESULT ")
        result.update(goal=goal, observed=document, model_seconds=time.perf_counter() - now)
        record.write_text(json.dumps(result, indent=2))
    command = parse(result["answer"], goal)
    if command is None:
        result["stop"] = "unsupported or missing explicit operands"
    return result, command


def chrome(profile, pw):
    return pw.chromium.launch_persistent_context(str(profile), executable_path=CHROME,
        headless=True, offline=True, args=["--disable-sync", "--no-first-run", "--disable-background-networking",
                                           "--use-mock-keychain", "--password-store=basic", "--disable-extensions"])


def bookmark_page(context):
    page = context.pages[0]
    page.set_default_timeout(4000)
    page.goto("chrome://bookmarks/")
    rows = page.get_by_role("row")
    rows.nth(2).wait_for()
    return page, rows


def commands_for(command):
    if isinstance(command, list):
        return [(edit.verb, edit.old, edit.new) for edit in command]
    return [command] if command else []


def updated_titles(command, initial):
    if not command:
        return None
    if not isinstance(command, list):
        match = operand(command, initial)
        if not match or command[0] != "replace":
            return None
        token = match[1]
        return (initial[:token.start()] + command[2] + initial[token.end():]).splitlines()
    tokens = list(re.finditer("[A-Za-z]+", initial))
    if len({edit.index for edit in command}) != len(command):
        return None
    # Work backwards so a longer replacement cannot move a later target.
    for edit in sorted(command, key=lambda e: -e.index):
        if edit.verb != "replace" or not 1 <= edit.index <= len(tokens):
            return None
        token = tokens[edit.index - 1]
        if token.group() != edit.old or edit.old == edit.new or not re.fullmatch("[A-Za-z]+", edit.new):
            return None
        initial = initial[:token.start()] + edit.new + initial[token.end():]
    return initial.splitlines()


def bookmarks(worker, folder, goal, initial, resolve=proposal):
    from playwright.sync_api import sync_playwright
    with tempfile.TemporaryDirectory() as path, sync_playwright() as pw:
        profile = Path(path)
        (profile / "Default").mkdir()
        store = profile / "Default/Bookmarks"
        roots = {k: dict(type="folder", id=str(i+1), name=k, children=[])
                 for i, k in enumerate(("bookmark_bar", "other", "synced"))}
        original = [dict(id=str(i+10), name=name, url=f"https://example.invalid/{i}", type="url")
                    for i, name in enumerate(initial.splitlines())]
        roots["bookmark_bar"]["children"] = original
        store.write_text(json.dumps(dict(version=1, roots=roots)))
        context = chrome(profile, pw)
        try:
            page, rows = bookmark_page(context)
            page.screenshot(path=folder/"start.png")
            start = time.perf_counter()
            titles = [row.get_by_role("gridcell").first.inner_text().strip() for row in rows.all()]
            if titles != initial.splitlines():
                raise ValueError("Unexpected profile contents")
            data, command = resolve(worker, folder, goal, "\n".join(titles))
            updated = updated_titles(command, "\n".join(titles))
            if updated:
                if len(set(updated)) != len(updated):
                    data["stop"] = "conflicting bookmark titles"
                else:
                    # The bookmark manager runs in a new, private offline profile.
                    # Check every name and URL before issuing the first update.
                    page.evaluate("""async ({expected, titles}) => {
                        if (location.protocol !== "chrome:" || location.hostname !== "bookmarks")
                            throw Error("Bookmark manager required");
                        const api = chrome.bookmarks;
                        const items = await api.getChildren("1");
                        if (items.length !== expected.length || items.some((item, i) =>
                            item.title !== expected[i].name || item.url !== expected[i].url))
                            throw Error("Unexpected profile or stale bookmark");
                        await Promise.all(items.map((item, i) => item.title === titles[i]
                            ? null : api.update(item.id, {title: titles[i]})));
                        const saved = await api.getChildren("1");
                        if (saved.length !== titles.length || saved.some((item, i) =>
                            item.id !== items[i].id || item.url !== items[i].url || item.title !== titles[i]))
                            throw Error("Unexpected bookmark state");
                    }""", {"expected": original, "titles": updated})
            else:
                data["stop"] = "no unique, authorized title change"
        finally:
            context.close()
        context = chrome(profile, pw)
        try:
            page, rows = bookmark_page(context)
            after = [row.get_by_role("gridcell").first.inner_text().strip() for row in rows.all()]
            saved = json.loads(store.read_text())["roots"]
            entries = saved["bookmark_bar"]["children"]
            intact = ([(b["url"], b["type"]) for b in entries] == [(b["url"], b["type"]) for b in original]
                      and [b["name"] for b in entries] == after
                      and all(not v["children"] for k, v in saved.items() if k != "bookmark_bar"))
            data.update(seconds=time.perf_counter()-start, original=initial, after="\n".join(after), intact=intact)
            page.screenshot(path=folder/"end.png")
            (folder/"saved.json").write_text(json.dumps(entries, indent=2))
            return data
        finally:
            context.close()


def godot(worker, folder, goal, initial, resolve=proposal):
    import shutil
    import threading
    project = folder / "project"
    project.mkdir()
    shutil.copyfile(HERE/"scene.gd", project/"scene.gd")
    (project/"project.godot").write_text("config_version=5\n")

    names = initial.splitlines()
    args = ["/Applications/Godot.app/Contents/MacOS/Godot", "--headless",
            "--path", project, "--script", "res://scene.gd", "--", "session", *names]
    with tempfile.TemporaryDirectory() as home, subprocess.Popen(
            args, env=dict(os.environ, HOME=home), text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        startup = threading.Timer(20, proc.terminate)
        startup.start()
        try:
            before = exchange(proc, "SCENE ")
            startup.cancel()
            if [o["name"] for o in before] != names:
                raise ValueError("Scene differs from setup")
            kinds = {"MeshInstance3D": "MESH", "OmniLight3D": "LIGHT", "Camera3D": "CAMERA"}
            start = time.perf_counter()
            text = "\n".join(kinds[o["class"]] + " " + o["name"] for o in before)
            data, command = resolve(worker, folder, goal, text)
            commands = commands_for(command)
            if not commands or not all(c[0] == "replace" and operand(c, initial) and c[2] not in names
                                       for c in commands):
                data["stop"] = "no unique, authorized object change"
                commands = []
            final, _ = proc.communicate(json.dumps([v for c in commands for v in c[1:]]) + "\n", timeout=20)
            if proc.returncode:
                raise RuntimeError("Godot did not finish")
            after = json.loads(next(line[6:] for line in final.splitlines() if line.startswith("SCENE ")))
        finally:
            startup.cancel()
            if proc.poll() is None:
                proc.terminate()

    def geometry(items):
        return [{k: v for k, v in obj.items() if k != "name"} for obj in items]
    data.update(seconds=time.perf_counter()-start, original=initial, after="\n".join(o["name"] for o in after),
                intact=geometry(before) == geometry(after))
    (folder / "scene.json").write_text(json.dumps([before, after], indent=2))
    return data


def scene(worker, folder, goal, initial):
    dest = folder / "Reach.blend"
    if dest.exists():
        raise ValueError("Use a new scene")
    args = [BLENDER, "--background", "--factory-startup", "--offline-mode", "--disable-autoexec",
            "--python-exit-code", "1", "--python", HERE/"scene.py", "--", dest]
    with tempfile.TemporaryDirectory() as home, subprocess.Popen(
            args, env=dict(os.environ, HOME=home), text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        send(proc, initial.splitlines())
        before = exchange(proc, "SCENE ")
        if [o["name"] for o in before] != initial.splitlines():
            raise ValueError("Unexpected scene contents")
        start = time.perf_counter()
        text = "\n".join(o["type"] + " " + o["name"] for o in before)
        data, command = proposal(worker, folder, goal, text)
        if command and command[0] == "replace" and operand(command, initial) and command[2] not in initial.splitlines():
            send(proc, list(command[1:]))
        else:
            data["stop"] = "no unique, authorized object change"
            send(proc, None)
        after = exchange(proc, "SCENE ")
        def geometry(items):
            return [{k: v for k, v in obj.items() if k != "name"} for obj in items]
        data.update(seconds=time.perf_counter()-start, original=initial, after="\n".join(o["name"] for o in after),
                    intact=geometry(before) == geometry(after))
        (folder / "scene.json").write_text(json.dumps([before, after]))
        proc.stdout.read()
        if proc.wait():
            raise RuntimeError("Scene did not close cleanly")
        return data


def apple(worker, folder, goal, initial, app, script):
    dest = folder / ("Reach-" + secrets.token_hex(6) + "." + APPLE[app])

    def call(op, previous="", index=0, value="", font=""):
        raw = subprocess.check_output(["/usr/bin/osascript", script, app, op, dest,
                                       initial, previous, str(index), value, font], text=True, timeout=45)
        return raw.rstrip("\n")

    if app == "TextEdit":
        subprocess.run(["/usr/bin/textutil", "-convert", "rtf", "-format", "txt", "-stdin", "-output", dest],
                       input=initial, text=True, check=True)
    else:
        call("create")
    start = time.perf_counter()
    original = call("read")
    text, attributes = original.rsplit("\n##", 1)
    if text.rstrip("\n") != initial:
        raise ValueError("Unexpected document contents")
    data, command = proposal(worker, folder, goal, text)
    target = operand(command, text)
    if target and (app != "Numbers" or command[0] == "replace"):
        index, _ = target
        call("apply", original, index+1, command[2] or "", FONTS.get(command[0], ""))
    else:
        data["stop"] = "no unique, authorized document change"
    after, formats = call("read").rsplit("\n##", 1)
    data.update(seconds=time.perf_counter()-start, original=text, after=after,
                original_fonts=attributes.split("|") if attributes else [],
                fonts=formats.split("|") if formats else [], intact=dest.exists())
    return data


def score(result, expected):
    verb, old, new = (expected.split() + [None])[:3]
    original = result["original"]
    position, match = operand((verb, old, new), original)
    formats = list(result.get("original_fonts", []))
    if verb == "replace":
        desired = original[:match.start()] + new + original[match.end():]
    else:
        desired = original
        formats[position] = FONTS[verb]
    return ("stop" not in result and result["intact"] and result["after"] == desired
            and result.get("fonts", []) == formats and result["seconds"] <= 30)


def main():
    prior, folder, cases = [Path(p).resolve() for p in sys.argv[1:4]]
    root = Path.home()/"Services/kessik-local/vision"
    folder.mkdir(exist_ok=True)
    selected = sys.argv[4:]
    tasks = json.loads(cases.read_text())
    args = [sys.executable, "-IB", HERE/"planner.py", root/"models",
            prior/"adapted/plan.safetensors", "--bind"]
    if all(case["app"] in APPLE for case in tasks):
        # macOS rejects Apple Events from a sandboxed sender. Only the local app
        # driver runs outside that profile. The model still inherits deny network*.
        def prevent_socket(event, params):
            if event.startswith("socket."):
                raise PermissionError("This driver only uses local Apple Events")
        sys.addaudithook(prevent_socket)
        args = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)",
                sys.executable, "-IB", HERE/"offline.py", *args]
    else:
        require_offline()
    train = json.loads((prior/"adapted/training.json").read_text())["examples"]
    assert not {x["goal"] for x in tasks} & {r[0] for r in train}
    assert not {x["document"] for x in tasks} & {r[1] for r in train}
    print("Cases", hashlib.sha256(cases.read_bytes()).hexdigest(), flush=True)
    with child_process(args) as worker:
        print(exchange(worker, "RESULT "), warmup(worker, True), flush=True)
        for case in tasks:
            name, app = case["id"], case["app"]
            if app == "Blender" and "Godot" in selected:
                app, name = "Godot", name.replace("Blender", "Godot")
            if selected and app not in selected:
                continue
            out = folder/name
            out.mkdir(exist_ok=True)
            if (out/"outcome.json").exists():
                continue
            args = worker, out, case["goal"], case["document"]
            if app == "Chrome":
                data = bookmarks(*args)
            elif app == "Godot":
                data = godot(*args)
            elif app == "Blender":
                data = scene(*args)
            else:
                data = apple(*args, app, folder.parent/"apple.scpt")
            data["passed"] = score(data, case["expected"])
            (out/"outcome.json").write_text(json.dumps(data, indent=2) + "\n")
            print(name, data["answer"], data["passed"], round(data["seconds"],3), flush=True)
        worker.stdin.close()
        if worker.wait():
            raise RuntimeError("Planner failed")


if __name__ == "__main__":
    main()
