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


def prepare(page, current=lambda: True):
    expected = None
    permitted = False

    def trusted(source):
        return source["page"] is page and source["frame"] is page.main_frame and page.url == URL

    def values():
        return page.locator("textarea").evaluate_all(
            "els => els.map(e => [e.dataset.project, e.dataset.app, e.value])")

    def permit(source):
        nonlocal permitted
        if not trusted(source) or not current() or not expected or permitted:
            return False
        permitted = True
        return values() == expected[0] and current()

    def readback(source):
        nonlocal expected
        proof, expected = expected, None
        return bool(trusted(source) and current() and permitted and proof and
                    values() == proof[1] and current())

    def review(source, history):
        nonlocal expected, permitted
        expected, permitted = None, False
        if not trusted(source):
            return {"error": "Wrong document."}
        answer = plan(history)
        if answer.get("confirmation") and answer.get("body"):
            before = values()
            keys = [[p["name"], app] for p in PROJECTS for app in p["fields"]]
            target = [answer["project"], answer["destination"]]
            if ([field[:2] for field in before] == keys and keys.count(target) == 1 and
                    before[keys.index(target)][2] == ""):
                after = [field.copy() for field in before]
                after[keys.index(target)][2] = answer["body"]
                expected = before, after
        return answer

    page.set_default_timeout(5000)
    page.expose_binding("reviewDraft", review)
    page.expose_binding("reviewPermit", permit)
    page.expose_binding("reviewReadback", readback)
    page.goto(URL)
    if page.url != URL:
        raise RuntimeError("The local document did not open.")
    page.evaluate(SCRIPT, PROJECTS)


def reference(code, destination, style):
    global PROJECTS, REQUEST
    rows = json.loads((ROOT / "reference.json").read_text())
    found = [row for row in rows if row[0] == code]
    if len(found) != 1 or destination not in ("guide", "Claude", "ChatGPT") or style not in ("full", "brief"):
        raise ValueError("Unknown reference.")
    lines = []
    for name, hint, title, url in rows:
        lines.extend([name, f"{hint} ({title})"])
    PROJECTS = [dict(name="Reference", terminal=["FAIL " + code], pairedGuide=True,
                     chrome=lines, fields={"Claude": "", "ChatGPT": ""})]
    REQUEST = "Find the matching section"
    if destination != "guide":
        REQUEST += " and draft a question for " + destination
    return found[0]


def check_reference(page, row, destination, style="full"):
    name, hint, title, url = row
    expected = f"Reference | FAIL {name}\n{name} - {hint} ({title})"
    if destination != "guide":
        expected += "\nWhat should I check first, and how can I verify the fix?"
        if style == "brief":
            expected = f"FAIL {name} / What should I check?"
    if (page.url != URL or page.locator("#preview").text_content() != expected or
            page.locator("textarea").evaluate_all("els => els.map(e => [e.dataset.app,e.value])") !=
            [["Claude", ""], ["ChatGPT", ""]] or not page.evaluate("document.hasFocus() && !document.hidden") or
            page.locator("#guide .hit").all_text_contents() != [name, f"{hint} ({title})"] or
            page.locator("#source").inner_text().strip() != "FAIL " + name or
            page.locator("#status").get_attribute("data-state") != ("answered" if destination == "guide" else "ready") or
            (destination != "guide" and page.locator("#destination").inner_text() != f"Reference / {destination} test draft")):
        raise RuntimeError("Could not verify the reference.")
    page.locator("h1").evaluate("(el, name) => el.textContent = name", name + " / Offline reference")
    page.locator("main > .muted").evaluate("(el, text) => el.textContent = text",
        "Example output only. No terminal text copied. Source: " + url)


def run():
    headless = sys.argv[1:] == ["--preview"]
    standby = sys.argv[1:] == ["--standby"]
    args = sys.argv[2:] if sys.argv[1:2] == ["--reference"] else None
    if args is None and sys.argv[1:] and not (standby or headless):
        raise ValueError("Unknown launch mode.")
    with sync_playwright() as pw:
        if standby:
            # A single bounded pipe message. Leave any subsequent Stop byte unread.
            if not select.select([sys.stdin], [], [], 35)[0]:
                return
            line = bytearray()
            while len(line) < 96:
                c = os.read(0, 1)
                if not c or c == b"\x01":
                    return
                if c == b"\n":
                    break
                line.extend(c)
            else:
                return
            args = line.decode("ascii").split("\t")
        row = reference(*args) if args is not None else None
        with TemporaryDirectory() as profile:
            show(pw, profile, headless, row, args)


def show(pw, profile, headless, row, args):
    if row and select.select([sys.stdin], [], [], 0)[0]:
        return
    browser = launch(pw, profile, headless)
    try:
        page = browser.pages[0]
        if row and select.select([sys.stdin], [], [], 0)[0]:
            return
        enabled = False

        def current():
            return enabled and not select.select([sys.stdin], [], [], 0)[0]

        prepare(page, current)
        if row:
            if args[2] == "brief" and args[1] != "guide":
                page.evaluate("window.reachShorten()")
            check_reference(page, row, args[1], args[2])
            if select.select([sys.stdin], [], [], 0)[0]:
                return
            os.write(1, bytes([1]))
        enabled = True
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
                enabled = False
                if row:
                    # A canceled reference must not retain a clickable review.
                    # Keep any filled field so a manual edit is never discarded.
                    if page.url == URL and page.evaluate("window.reachCanClose?.() === true"):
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
