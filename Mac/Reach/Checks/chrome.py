"""Run only through check.sh with IP networking denied and a private TMPDIR."""
import time
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

start = time.perf_counter()
with TemporaryDirectory() as profile, sync_playwright() as pw:
    browser = pw.chromium.launch_persistent_context(
        profile, executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        headless=True, offline=True, args=["--disable-sync", "--no-first-run", "--disable-background-networking",
                                         "--use-mock-keychain", "--password-store=basic", "--disable-extensions"])
    try:
        page = browser.pages[0]
        for number, (margin, colors, heading) in enumerate([
            (62, "color:#162238;background:#fff", "Token refresh"),
            (385, "color:white;background:#182133", "Cache rebuild"),
        ]):
            doc = Path("build/91503") / f"guide{number}.html"
            doc.write_text(f"""<!DOCTYPE html><meta charset="utf-8"><title>Build guide</title>
<style>body{{font:30px Helvetica;margin:65px {margin}px 0; margin-right:0;{colors}}}</style>
<h1>Build guide</h1><p>Packaging</p><p>Review the signed output.</p>
<h2>{heading}</h2><p>Validate the entry before use.</p>""")
            page.goto(doc.resolve().as_uri())
            assert page.title() == "Build guide"
            page.screenshot(path=doc.with_suffix(".png"))
            rect = page.locator("h2").bounding_box()
            doc.with_suffix(".bounds").write_text(f"{rect['x']} {rect['y']} {rect['height']}")
    finally:
        browser.close()
print("Chrome setup, two pages, screenshots and teardown ms", round(1000 * (time.perf_counter() - start), 2))
