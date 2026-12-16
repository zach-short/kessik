import json
import os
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


def plan(review):
    if not isinstance(review, dict):
        return {"error": "Start a new review."}
    history = review.get("history")
    guides = review.get("guides")
    if not isinstance(history, list) or len(history) > 24 or not isinstance(guides, dict):
        return {"error": "Start a new review."}
    if any(not isinstance(q, str) or len(q.encode()) > 512 for q in history):
        return {"error": "Use a shorter question."}
    projects = []
    for project in PROJECTS:
        guide = guides.get(project["name"], project["chrome"])
        if (not isinstance(guide, list) or not 2 <= len(guide) <= 400 or len(guide) % 2 or
                any(not isinstance(line, str) or not line.strip() or len(line.encode()) > 1200 for line in guide)):
            return {"error": "Use alternating headings and guidance lines."}
        projects.append(dict(project, chrome=guide))
    data = json.dumps(dict(projects=projects, requests=[REQUEST, *history])).encode()
    if len(data) > 390000:
        return {"error": "Choose a shorter test guide."}
    result = subprocess.run([APP, "--json"], input=data, check=True, capture_output=True, timeout=5)
    answer = json.loads(result.stdout)[-1]
    if answer.get("windowProposal") or (answer.get("destination") and not answer.get("confirmation")):
        return {"error": "Use a check or guide from this test page."}
    if not answer.get("body") and not answer["choices"] and not answer.get("partial"):
        return {"error": answer["status"]}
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
