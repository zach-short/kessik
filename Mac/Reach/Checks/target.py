"""A short-lived, offline Chrome document. Only the owner starts the visible version."""
import json
import subprocess
import sys
import time
from pathlib import Path
from tempfile import TemporaryDirectory

from playwright.sync_api import sync_playwright


def propose(page, query):
    # The app receives plain lines and a separate request. It cannot select a DOM operation.
    initial = page.locator("main > h2, main > p").all_text_contents()
    log = Path("Checks/terminal.txt").read_text().splitlines()
    test = dict(projects=[dict(name="Example", terminal=log, chrome=initial)], requests=[query])
    reply = subprocess.run(["build/91503/Reach.app/Contents/MacOS/Reach", "--json"],
                           input=json.dumps(test).encode(), capture_output=True, check=True)
    answer = json.loads(reply.stdout)[0]
    print(answer.get("destination", ""), answer.get("body", answer["status"]), flush=True)
    return initial, answer


def mark(page, url, initial, section):
    if not section or initial.count(section) != 1:
        return False
    # Select the line in this private page only. A text change or navigation cancels the action.
    return page.evaluate("""([url, initial, index]) => {
        if (location.href !== url || document.visibilityState !== 'visible' || !document.hasFocus()) return false;
        const lines = Array.from(document.querySelectorAll('main > h2, main > p'));
        if (JSON.stringify(lines.map(e => e.textContent)) !== JSON.stringify(initial)) return false;
        const line = lines[index];
        line.style.background = '#ffe095';
        line.style.color = '#1b2134';
        line.scrollIntoView({block:'center', behavior:'instant'});
        const box = line.getBoundingClientRect();
        return box.top >= 0 && box.bottom <= innerHeight &&
               getComputedStyle(line).backgroundColor === 'rgb(255, 224, 149)';
    }""", [url, initial, initial.index(section)])


def preview(page, url, lines, answer):
    return page.evaluate(Path("Checks/preview.js").read_text(), dict(
        url=url, lines=lines, destination=answer.get("destination"), body=answer.get("body")))


def entry_checks(page, url, lines, answer, before):
    def values():
        return page.locator("textarea").evaluate_all("nodes => nodes.map(n => n.value)")

    for intervention in ("stop", "blur", "edit", "occupied", "success"):
        page.goto("about:blank")
        page.goto(url)
        proposed = answer
        if intervention == "occupied":
            _, proposed = propose(page, "Enter in ChatGPT: Keep the first note")
        assert values() == before
        assert preview(page, url, lines, proposed)
        expected = before.copy()
        if intervention == "stop":
            page.locator("#stop").click()
        elif intervention == "blur":
            page.evaluate("window.dispatchEvent(new Event('blur'))")
        elif intervention == "edit":
            page.locator("textarea").first.fill("Owner correction")
            expected[0] = "Owner correction"
        elif intervention == "success":
            expected[0] = answer["body"]
            page.locator("#place").click()
            assert "Verified" in page.locator("[role=status]").inner_text()
        assert page.locator("#place").is_disabled()
        page.evaluate("document.querySelector('#place').click()")
        assert values() == expected, intervention
    print("Five disposable browser entry states checked")


def run():
    headless = sys.argv[1:] == ["--check"]
    if len(sys.argv) > 2:
        raise SystemExit("Supply one quoted test request.")
    query = "Find the matching section and draft a question for Claude" if headless else next(iter(sys.argv[1:]), "")
    start = time.perf_counter()
    url = Path("Checks/target.html").resolve().as_uri()
    with TemporaryDirectory() as profile, sync_playwright() as pw:
        browser = pw.chromium.launch_persistent_context(
            profile, executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
            headless=headless, offline=True, args=["--disable-sync", "--no-first-run", "--disable-background-networking",
                                                  "--use-mock-keychain", "--password-store=basic", "--disable-extensions"])
        try:
            page = browser.pages[0]
            page.goto(url)
            if headless or query:
                before = page.locator("textarea").evaluate_all("nodes => nodes.map(n => n.value)")
                ready = time.perf_counter()
                lines, answer = propose(page, query)
                marked = mark(page, url, lines, answer.get("section"))
                if not marked and answer.get("section"):
                    print("No verified selection.")
            if headless:
                assert marked
                assert page.locator('main > h2[style]').all_text_contents() == ["Export index"]
                assert answer["destination"] == "Claude" and "Compare row counts before archiving." in answer["body"]
                assert page.locator("textarea").evaluate_all("nodes => nodes.map(n => n.value)") == before
                end = time.perf_counter()
                assert not mark(page, url, list(reversed(lines)), answer["section"])
                print("Chrome setup / checked selection ms", round(1000*(ready-start), 2), round(1000*(end-ready), 2))
                entry_checks(page, url, lines, answer, before)
            else:
                if query and answer.get("destination"):
                    preview(page, url, lines, answer)
                print("Close this disposable Chrome window when finished.", flush=True)
                page.wait_for_event("close", timeout=0)
        finally:
            if browser.pages:
                browser.close()
    print("Target including setup and teardown ms", round(1000*(time.perf_counter()-start), 2))


if __name__ == "__main__":
    run()
