import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

ROOT = Path("build/91503").resolve()
OUT = ROOT / "journey"
spec = importlib.util.spec_from_file_location("packaged", ROOT / "Reach.app/Contents/Resources/Handoff/handoff.py")
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)
ORIGINAL = "Keep this existing draft."
BEFORE = ["", ORIGINAL, "", ""]
LABELS = [["Example", "Claude"], ["Example", "ChatGPT"], ["Orchard", "Claude"], ["Orchard", "ChatGPT"]]
QUESTION = "What should I check first, and how can I verify the fix?"
LINES = Path("Checks/Reporting-guide.txt").read_text().splitlines()
GUIDE = list(zip(LINES[::2], LINES[1::2]))
assert len(GUIDE) == 36 and GUIDE[31][0] == "Export index"
EXPECTED = "Example | FAIL  Export index\nExport index - Count the rows in the regional file.\n" + QUESTION


def check(page, expected):
    labels = page.locator("textarea").evaluate_all("nodes => nodes.map(n => [n.dataset.project, n.dataset.app])")
    actual = page.locator("textarea").evaluate_all("nodes => nodes.map(n => n.value)")
    assert labels == LABELS and actual == expected, (labels, actual)
    assert page.locator("form, [type=submit]").count() == 0
    return actual


def state(page, desired):
    page.locator(f'#status[data-state="{desired}"]').wait_for(timeout=4000)


def ask(page, query, desired):
    page.locator("#request").fill(query)
    assert page.locator("#place").is_disabled()
    page.locator("#request").press("Enter")
    state(page, desired)


def fresh(browser, guide=GUIDE):
    page = browser.new_page()
    app.prepare(page)
    state(page, "ready")
    data = "\n".join(line for pair in guide for line in pair)
    page.locator("#guideFile").set_input_files(dict(name="local.txt", mimeType="text/plain", buffer=data.encode()))
    state(page, "changed")
    assert page.locator("#place").is_disabled()
    check(page, BEFORE)
    return page


def place(page, i, body):
    check(page, BEFORE)
    assert page.locator("#preview").text_content() == body
    assert page.locator("#destination").inner_text() == " / ".join(LABELS[i]) + " test draft"
    page.locator("#place").click()
    state(page, "verified")
    wanted = BEFORE.copy()
    wanted[i] = body
    print("independent readback", json.dumps(check(page, wanted)))
    target = page.locator("textarea").nth(i)
    assert target.is_editable()
    page.evaluate("window.scrollTo(0, 0)")
    capture = "resolved" if "Count the links." in body else f"placed-{i}"
    page.screenshot(path=OUT / f"{capture}.png", full_page=True)
    target.fill("Edited after verification")
    wanted[i] = "Edited after verification"
    check(page, wanted)
    page.close()


with TemporaryDirectory() as profile, sync_playwright() as pw:
    browser = app.launch(pw, profile, True)
    try:
        page = fresh(browser)
        ask(page, "Which check just failed?", "answered")
        assert page.locator("#preview").text_content() == "Example | FAIL  Export index"
        ask(page, "What does the guide recommend?", "answered")
        assert "Count the rows in the regional file." in page.locator("#preview").text_content()
        ask(page, "Use both to draft a concise question for Claude", "ready")
        assert page.locator("#guide .hit").all_text_contents() == list(GUIDE[31])
        page.screenshot(path=OUT / "proposal.png", full_page=True)
        place(page, 0, EXPECTED)

        page = fresh(browser)
        ask(page, "Which check just failed? Use the matching guide entry and draft a concise question for Claude.", "ready")
        assert page.locator("#preview").text_content() == EXPECTED
        ask(page, "ChatGPT instead", "occupied")
        assert page.locator("#place").is_disabled()
        check(page, BEFORE)
        ask(page, "Actually, use Orchard instead", "ready")
        place(page, 3, "Orchard | FAIL  Index refresh\nIndex refresh - Rebuild the catalog after changing the schema.\n" + QUESTION)

        page = fresh(browser)
        ask(page, "Preview a draft for Claude about the failed test and the relevant guide.", "ready")
        check(page, BEFORE)
        page.locator("#stop").click()
        state(page, "stopped")
        assert page.locator("#place").is_disabled()
        check(page, BEFORE)
        page.close()
        print("preview and cancellation preserved all fields")

        conflict = GUIDE[:31] + [("Export index for print", "Count the pages."), ("Export index for web", "Count the links.")]
        page = fresh(browser, conflict)
        ask(page, "Draft a concise question for Claude with the failed check and matching guide", "asked")
        assert page.locator("#choices button").count() == 2 and page.locator("#place").is_disabled()
        check(page, BEFORE)
        page.screenshot(path=OUT / "choices.png", full_page=True)
        page.locator("#choices button").nth(1).click()
        state(page, "ready")
        place(page, 0, "Example | FAIL  Export index\nExport index for web - Count the links.\n" + QUESTION)

        opposite = [("Export index", "Include the subtotal."), ("Export index", "Exclude the subtotal.")]
        page = fresh(browser, opposite)
        ask(page, "Which guide section matches the failed check?", "asked")
        assert page.locator("#place").is_disabled()
        check(page, BEFORE)
        page.locator("#choices button").nth(1).click()
        state(page, "answered")
        ask(page, "Draft a question for Claude using both", "ready")
        assert "Exclude the subtotal." in page.locator("#preview").text_content()
        assert "Include the subtotal." not in page.locator("#preview").text_content()
        check(page, BEFORE)
        print("contradictory guidance required a choice and the follow-up retained it")
        page.close()

        page = fresh(browser, GUIDE[:25])
        ask(page, "Draft a question for Claude using the guide and the failed check", "blocked")
        assert "Export index" in page.locator("#preview").text_content()
        assert "Chrome" in page.locator("#status").text_content()
        assert page.locator("#place").is_disabled()
        check(page, BEFORE)
        print("missing reference left the verified failure visible with entry disabled")
    finally:
        browser.close()
