import json
import os
import re
import select
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent
URL = (ROOT / "page.html").as_uri()
APP = ROOT.parents[1] / "MacOS/Reach"
PROJECTS = json.loads((ROOT / "projects.json").read_text())
SCRIPT = (ROOT / "page.js").read_text()
REQUEST = "Find the matching section and draft a question for Claude"


def plan(history):
    if not isinstance(history, list) or len(history) > 24:
        return {"error": "Start a new review."}
    requests = [REQUEST]
    project = 0
    for command in history:
        if not isinstance(command, str) or len(command) > 160:
            return {"error": "Use a short correction."}
        words = " ".join(command.lower().strip(" .!?").split())
        names = [p["name"].lower() for p in PROJECTS]
        named = re.sub(r"^(?:switch to|use|change to|try) ", "", words)
        if named in names or words in ("the other project", "other project", "switch projects"):
            index = names.index(named) if named in names else 1 - project
            if project != index:
                requests.append("the other project")
                project = index
        elif named in ("chatgpt", "claude", "chatgpt instead", "claude instead"):
            requests.append(named)
        elif re.fullmatch(r"(omit|drop|remove|leave out) (the |that )?(line [12]|line|check|guide|section|detail|failure)", words):
            phrase = words.replace("line 1", "check").replace("line 2", "section")
            requests.append(phrase)
        elif words in ("undo", "undo that") and len(requests) > 1:
            return {"error": "Use the Undo button to restore the previous review."}
        else:
            return {"error": "Try the other project, omit the guide, or use Claude."}
    data = dict(projects=PROJECTS, requests=requests)
    result = subprocess.run([APP, "--json"], input=json.dumps(data).encode(), check=True,
                            capture_output=True, timeout=5)
    answer = json.loads(result.stdout)[-1]
    if not answer.get("body") or answer.get("destination") not in PROJECTS[project]["fields"]:
        return {"error": answer["status"]}
    if answer["project"] != PROJECTS[project]["name"]:
        return {"error": "Project changed. Start a new review."}
    return answer


def launch(pw, profile, headless):
    browser = pw.chromium.launch_persistent_context(
        profile, executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        headless=headless, offline=True, viewport={"width": 1160, "height": 820},
        args=["--disable-sync", "--no-first-run", "--disable-background-networking", "--disable-extensions",
              "--use-mock-keychain", "--password-store=basic", "--disable-default-apps"])
    browser.route("**/*", lambda route: route.continue_() if route.request.url == URL else route.abort())
    return browser


def prepare(page):
    def review(source, history):
        if source["page"] is not page or source["frame"] is not page.main_frame or page.url != URL:
            return {"error": "Wrong document."}
        return plan(history)

    page.set_default_timeout(5000)
    page.expose_binding("reviewDraft", review)
    page.goto(URL)
    if page.url != URL:
        raise RuntimeError("The local document did not open.")
    page.evaluate(SCRIPT, PROJECTS)


def run():
    headless = sys.argv[1:] == ["--preview"]
    if sys.argv[1:] and not headless:
        raise ValueError("Unknown launch mode.")
    with TemporaryDirectory() as profile, sync_playwright() as pw:
        browser = launch(pw, profile, headless)
        try:
            page = browser.pages[0]
            prepare(page)
            if headless:
                print(json.dumps({"destination": page.locator("#destination").inner_text(),
                                  "preview": page.locator("#preview").text_content(),
                                  "ready": page.locator("#place").is_enabled(),
                                  "fields": page.locator("textarea").evaluate_all("nodes => nodes.map(n => n.value)")}))
                return
            while not page.is_closed():
                if select.select([sys.stdin], [], [], 0)[0]:
                    if not os.read(0, 1):
                        break
                    if page.url == URL:
                        page.evaluate("document.querySelector('#stop')?.click()")
                if page.is_closed():
                    break
                try:
                    page.wait_for_timeout(80)
                except Exception:
                    if not page.is_closed():
                        raise
        finally:
            if browser.pages:
                browser.close()


if __name__ == "__main__":
    run()
