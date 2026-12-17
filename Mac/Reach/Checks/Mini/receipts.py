"""Time through final confirmation on a visible, disposable page with the packaged bindings."""
import importlib.util
import time
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

out = Path("build/91503").resolve()
path = out / "Reach.app/Contents/Resources/Handoff/handoff.py"
spec = importlib.util.spec_from_file_location("handoff", path)
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)


def read(page, values):
    rows = page.locator("textarea").evaluate_all(
        "els => els.map(e => [e.dataset.project, e.dataset.app, e.value])")
    assert rows == [["Reference", "Claude", values[0]], ["Reference", "ChatGPT", values[1]]]
    assert page.locator("form, [type=submit]").count() == 0


with sync_playwright() as pw:
    for i, (code, target) in enumerate([("EADDRINUSE", "Claude"), ("ModuleNotFoundError", "ChatGPT")]):
        with TemporaryDirectory() as profile:
            start = time.monotonic()
            row = app.reference(code, target, "full")
            browser = app.launch(pw, profile, False)
            try:
                page = browser.pages[0]
                launched = time.monotonic()
                app.prepare(page)
                app.check_reference(page, row, target)
                read(page, ["", ""])
                full = time.monotonic()
                page.evaluate("window.reachShorten()")
                app.check_reference(page, row, target, "brief")
                expected = "FAIL " + code + " / What should I check?"
                assert page.locator("#preview").text_content() == expected
                read(page, ["", ""])
                short = time.monotonic()
                page.locator("#place").click()
                immediate = page.locator("#status").get_attribute("data-state")
                page.wait_for_selector('#status[data-state="verified"]', timeout=4000)
                values = ["", ""]
                values[i] = expected
                read(page, values)
                assert page.locator("#place").is_disabled()
                assert target in page.locator("#status").inner_text()
                end = time.monotonic()
                print(code, target, "first status", immediate, "launch, full, shorten, click to receipt, total ms",
                      *(round(1000 * x, 1) for x in (launched-start, full-launched, short-full, end-short, end-start)))
                page.screenshot(path=str(out / "mini" / (code + "-receipt.png")))
                page.locator("#again").click()
                page.wait_for_selector('#status[data-state="occupied"]')
                read(page, values)
                assert page.locator("#place").is_disabled()
            finally:
                browser.close()
