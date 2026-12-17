import importlib.util
import json
import sys
import time
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

ROOT = Path.cwd()
OUT = ROOT / "build/91503/relay"
QUERY = "Find the matching section and draft a question for Claude"
ORIGINAL = "Keep this existing draft."
QUESTION = "What should I check first, and how can I verify the fix?"
EXPECTED = "Example | FAIL  Export index\nExport index - Compare row counts before archiving.\n" + QUESTION


def module(path):
    spec = importlib.util.spec_from_file_location("handoff_module", path)
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


def values(page):
    return page.locator("textarea").evaluate_all("nodes => nodes.map(n => n.value)")


def verify(result, before, index, expected):
    wanted = before.copy()
    assert not wanted[index]
    wanted[index] = expected
    return result == wanted


def ms(start):
    return round((time.perf_counter()-start)*1000, 2)


def baseline():
    old = module(ROOT / "Checks/target.py")
    url = (ROOT / "Checks/target.html").as_uri()
    start = time.perf_counter()
    with TemporaryDirectory() as profile, sync_playwright() as pw:
        browser = pw.chromium.launch_persistent_context(
            profile, executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
            headless=True, offline=True, args=["--disable-sync", "--no-first-run", "--disable-background-networking",
                                             "--use-mock-keychain", "--password-store=basic", "--disable-extensions"])
        try:
            print("setup", ms(start))
            for _ in range(3):
                page = browser.new_page()
                turn = time.perf_counter()
                page.goto(url)
                before = values(page)
                assert before == ["", ORIGINAL]
                lines, answer = old.propose(page, QUERY)
                assert old.mark(page, url, lines, answer["section"])
                assert old.preview(page, url, lines, answer)
                assert page.locator("#review p").first.inner_text().replace("  ", " ").replace("\n", " ") == EXPECTED.replace("  ", " ").replace("\n", " ")
                assert page.locator("#place").is_visible()
                preview = ms(turn)
                page.locator("#place").click()
                assert verify(values(page), before, 0, EXPECTED)
                assert page.locator("textarea").first.is_editable()
                print("baseline preview full", preview, ms(turn))
                page.close()
        finally:
            browser.close()
    print("session", ms(start))


def ready(page):
    page.locator('#status[data-state="ready"]').wait_for(timeout=4000)


def confirmed(page):
    page.locator('#status[data-state="verified"]').wait_for(timeout=4000)


def correction(page, text):
    page.locator("#request").fill(text)
    assert page.locator("#place").is_disabled()
    page.locator("#request").press("Enter")


def fields(page):
    return page.locator("textarea").evaluate_all("nodes => nodes.map(n => [n.dataset.project, n.dataset.app])")


TARGETS = [["Example", "Claude"], ["Example", "ChatGPT"], ["Orchard", "Claude"], ["Orchard", "ChatGPT"]]
BEFORE = ["", ORIGINAL, "", ""]


def run_turn(browser, app, capture):
    page = browser.new_page()
    turn = time.perf_counter()
    app.prepare(page)
    ready(page)
    assert page.locator("#preview").text_content() == EXPECTED
    assert page.locator("#place").is_visible()
    preview = ms(turn)
    assert fields(page) == TARGETS and values(page) == BEFORE
    assert page.locator("#destination").inner_text() == "Example / Claude test draft"
    click = time.perf_counter()
    page.locator("#place").click()
    confirmed(page)
    assert fields(page) == TARGETS and verify(values(page), BEFORE, 0, EXPECTED)
    assert page.locator("textarea").first.is_editable()
    print("candidate preview full click", preview, ms(turn), ms(click))
    if capture:
        print("verified field readback", json.dumps(dict(zip(map("/".join, fields(page)), values(page)))))
        page.screenshot(path=OUT / "verified.png", full_page=True)
    page.locator("textarea").first.fill("Revised by the owner.")
    assert values(page) == ["Revised by the owner.", *BEFORE[1:]]
    page.close()


def session(app, capture):
    start = time.perf_counter()
    with TemporaryDirectory() as profile, sync_playwright() as pw:
        browser = app.launch(pw, profile, True)
        try:
            print("setup", ms(start))
            for i in range(3):
                run_turn(browser, app, capture and i == 2)
        finally:
            browser.close()
    print("session", ms(start))


def challenge(app):
    start = time.perf_counter()
    with TemporaryDirectory() as profile, sync_playwright() as pw:
        browser = app.launch(pw, profile, True)
        try:
            def fresh():
                page = browser.new_page()
                app.prepare(page)
                ready(page)
                assert fields(page) == TARGETS and values(page) == BEFORE
                return page

            page = fresh()
            page.screenshot(path=OUT / "review.png", full_page=True)
            page.set_viewport_size({"width": 570, "height": 1600})
            page.evaluate("new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))")
            assert fields(page) == TARGETS and values(page) == BEFORE
            assert page.evaluate("document.body.scrollWidth <= innerWidth && document.body.scrollHeight <= innerHeight")
            page.screenshot(path=OUT / "narrow.png")
            page.evaluate("document.querySelector('#fields').style.direction = 'rtl'")
            correction(page, "the other project")
            ready(page)
            assert page.locator("#destination").inner_text() == "Orchard / Claude test draft"
            assert "Rebuild the catalog" in page.locator("#preview").inner_text()
            correction(page, "leave out line 2")
            ready(page)
            intended = "Orchard | FAIL  Index refresh\n" + QUESTION
            assert page.locator("#preview").text_content() == intended
            page.locator("#place").click()
            confirmed(page)
            assert verify(values(page), BEFORE, 2, intended)
            assert not verify([intended, ORIGINAL, "", ""], BEFORE, 2, intended)
            assert not verify([intended, ORIGINAL, intended, ""], BEFORE, 2, intended)
            print("corrected project and omission verified, wrong and duplicate destinations rejected")
            page.close()

            page = fresh()
            correction(page, "omit line 1")
            ready(page)
            assert page.locator("#preview").text_content() == EXPECTED.split("\n", 1)[1]
            page.locator("#undo").click()
            ready(page)
            assert page.locator("#preview").text_content() == EXPECTED and values(page) == BEFORE
            correction(page, "send the draft")
            page.locator('#status[data-state="blocked"]').wait_for()
            assert page.locator("#place").is_disabled() and values(page) == BEFORE
            page.locator("#again").click()
            ready(page)
            assert page.locator("#preview").text_content() == EXPECTED and values(page) == BEFORE
            print("undo and recovery from unsupported input preserved every field")
            page.close()

            page = fresh()
            correction(page, "ChatGPT instead")
            page.locator('#status[data-state="occupied"]').wait_for()
            assert page.locator("#place").is_disabled() and values(page) == BEFORE
            correction(page, "switch to Orchard")
            ready(page)
            page.locator("#place").click()
            confirmed(page)
            assert verify(values(page), BEFORE, 3, "Orchard | FAIL  Index refresh\nIndex refresh - Rebuild the catalog after changing the schema.\n" + QUESTION)
            print("occupied destination preserved through recovery")
            page.close()

            for label, change in {
                "replaced element": "t.replaceWith(t.cloneNode(true))",
                "duplicate identity": "document.querySelector('#fields').append(t.cloneNode(true))",
                "changed identity": "t.dataset.project = 'Orchard'",
                "changed source": "document.querySelector('#guide').textContent = 'New version'",
                "changed title": "document.title = 'Different guide'",
                "stale preview": "document.querySelector('#preview').textContent = 'Different text'",
                "read only": "t.readOnly = true",
            }.items():
                page = fresh()
                page.evaluate("() => {const t = document.querySelector('textarea'); " + change + "}")
                before = values(page)
                page.locator("#place").click()
                assert page.locator("#place").is_disabled() and values(page) == before
                assert page.locator("#status").get_attribute("data-state") == "stopped"
                print(label, "blocked")
                page.close()

            for label in ("blur", "stop", "escape", "typing", "competing edit"):
                page = fresh()
                before = BEFORE.copy()
                if label == "blur":
                    page.evaluate("window.dispatchEvent(new Event('blur'))")
                elif label == "stop":
                    page.locator("#stop").click()
                elif label == "escape":
                    page.keyboard.press("Escape")
                elif label == "typing":
                    page.locator("#request").fill("the other project")
                else:
                    page.locator("textarea").first.fill("Owner text")
                    before[0] = "Owner text"
                assert page.locator("#place").is_disabled()
                page.evaluate("document.querySelector('#place').click()")
                assert values(page) == before
                page.close()
                print(label, "preserved")

            page = fresh()
            page.evaluate("""() => {
                const target = document.querySelector('textarea');
                const property = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value');
                window.writes = 0;
                Object.defineProperty(target, 'value', {
                    get() {return property.get.call(this)},
                    set(value) {window.writes++; property.set.call(this, value)}
                });
            }""")
            page.locator("#place").dblclick()
            confirmed(page)
            assert page.evaluate("window.writes") == 1 and verify(values(page), BEFORE, 0, EXPECTED)
            page.locator("#again").click()
            page.locator('#status[data-state="occupied"]').wait_for()
            assert page.locator("#place").is_disabled() and page.evaluate("window.writes") == 1
            print("duplicate confirmation yielded exactly one write")
            page.close()

            for stop in (True, False):
                page = fresh()
                page.evaluate("""() => {
                    const original = window.reviewDraft;
                    window.reviewDraft = async history => {
                        window.reviewDraft = original;
                        const reply = await original(history);
                        return new Promise(resolve => {window.release = () => resolve(reply)});
                    };
                }""")
                correction(page, "other project")
                # The offline page forbids eval. Poll the same condition with a bounded wait.
                deadline = time.monotonic() + 5
                while not page.evaluate("typeof window.release === 'function'"):
                    if time.monotonic() >= deadline:
                        raise TimeoutError("Delayed review callback was not installed.")
                    page.wait_for_timeout(10)
                if stop:
                    page.locator("#stop").click()
                else:
                    correction(page, "omit the guide")
                    ready(page)
                page.evaluate("window.release()")
                page.evaluate("new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))")
                assert values(page) == BEFORE
                if stop:
                    assert page.locator("#place").is_disabled()
                    print("stop at reply delivery prevented entry")
                else:
                    page.locator("#place").click()
                    confirmed(page)
                    assert verify(values(page), BEFORE, 0, "Example | FAIL  Export index\n" + QUESTION)
                    print("late change could not displace the newer review")
                page.close()
        finally:
            browser.close()
    print("challenge setup through cleanup", ms(start))


if __name__ == "__main__":
    if sys.argv[1:] == ["baseline"]:
        baseline()
        baseline()
    elif sys.argv[1:] == ["launch"]:
        preview = json.load(sys.stdin)
        assert preview == dict(destination="Example / Claude test draft", preview=EXPECTED, ready=True, fields=BEFORE)
        print("standalone launch verified", json.dumps(preview))
    elif sys.argv[1:] == ["product"]:
        product = module(ROOT / "build/91503/Reach.app/Contents/Resources/Handoff/handoff.py")
        session(product, False)
        session(product, True)
        challenge(product)
    else:
        raise SystemExit("Use baseline, launch or product.")
