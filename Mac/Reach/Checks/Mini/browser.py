"""Only the bundled page in a fresh offline Chrome profile. Use the network sandbox in browser.sh."""
import importlib.util
import json
import subprocess
import sys
import time
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

out = Path("build/91503").resolve()
bundle = out / "Reach.app/Contents"
path = bundle / "Resources/Handoff/handoff.py"
spec = importlib.util.spec_from_file_location("reference", path)
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)
cases = ["what happened here?", "find the matching section and draft a question for Claude",
         "Actually, put it in ChatGPT instead.", "Make that shorter.", "Stop. That is the wrong one.",
         "Continue where we left off."]
data = json.dumps(dict(projects=[dict(name="River", terminal=["FAIL Export index"],
                  chrome=["Export index", "Compare row counts."])], requests=cases)).encode()
now = lambda: time.monotonic_ns()/1e6
for base in [out / "mini-before", out]:
    for _ in range(2):
        t = now()
        result = subprocess.check_output([base / "Reach.app/Contents/MacOS/Reach", "--json"], input=data)
        print("cold CLI ms", now()-t, result.decode())
        if base == out:
            answers = json.loads(result)
            assert answers[2]["destination"] == answers[3]["destination"] == "ChatGPT"
            assert len(answers[3]["body"]) < len(answers[2]["body"])
            assert not any(a.get("body") for a in answers[4:])

def read(page, values):
    actual = page.locator("textarea").evaluate_all("els => els.map(el => [el.dataset.app, el.value])")
    assert actual == list(map(list, zip(["Claude", "ChatGPT"], values))), actual
    assert page.locator("form").count() == 0

with sync_playwright() as pw:
    for i, (code, target) in enumerate([("EADDRINUSE", "Claude"), ("ModuleNotFoundError", "ChatGPT")]):
        with TemporaryDirectory() as profile:
            t = now()
            row = helper.reference(code, target, "full")
            browser = helper.launch(pw, profile, False)
            try:
                page = browser.pages[0]
                launched = now()
                helper.prepare(page)
                helper.check_reference(page, row, target)
                read(page, ["", ""])
                assert page.locator("#guide .hit").first.text_content() == code
                assert page.locator("#destination").inner_text() == f"Reference / {target} test draft"
                assert code in page.locator("#preview").text_content()
                preview = now()
                page.evaluate("window.reachShorten()")
                helper.check_reference(page, row, target, "brief")
                expected = f"FAIL {code} / What should I check?"
                assert page.locator("#preview").text_content() == expected
                read(page, ["", ""])
                short = now()
                page.locator("#place").click()
                # Keep the earlier immediate check available to reproduce its timing.
                if "--immediate" not in sys.argv:
                    page.wait_for_selector('#status[data-state="verified"]', timeout=4000)
                values = ["", ""]
                values[i] = expected
                read(page, values)
                assert page.locator("#status").get_attribute("data-state") == "verified"
                print(code, "launch, review, shorten, click through readback, total ms",
                      launched-t, preview-launched, short-preview, now()-short, now()-t)
                page.screenshot(path=str(out / "mini" / (code + ".png")))
                page.locator("#again").click()
                page.wait_for_selector('#status[data-state="occupied"]')
                read(page, values)
                assert page.locator("#place").is_disabled()
            finally:
                browser.close()
