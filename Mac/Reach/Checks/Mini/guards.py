"""Use the packaged permit and independent readback path in isolated Chrome."""
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

path = Path("build/91503/Reach.app/Contents/Resources/Handoff/handoff.py").resolve()
spec = importlib.util.spec_from_file_location("handoff", path)
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)
row = app.reference("EADDRINUSE", "ChatGPT", "brief")
expected = "FAIL EADDRINUSE / What should I check?"
allowed = True


def state(page, name):
    page.wait_for_selector('#status[data-state="' + name + '"]')


def read(page, target=""):
    fields = page.locator("textarea").evaluate_all("els => els.map(e => [e.dataset.app, e.value])")
    assert fields == [["Claude", ""], ["ChatGPT", target]], fields


def fresh(browser):
    global allowed
    allowed = True
    page = browser.new_page()
    app.prepare(page, lambda: allowed)
    page.evaluate("window.reachShorten()")
    app.check_reference(page, row, "ChatGPT", "brief")
    read(page)
    return page


with TemporaryDirectory() as profile, sync_playwright() as pw:
    browser = app.launch(pw, profile, True)
    try:
        for change in ("#preview", "#source", "#destination", "#place", "title"):
            page = fresh(browser)
            page.locator(change).evaluate("e => {const old=e.innerHTML; e.textContent='Changed'; e.innerHTML=old}")
            page.locator("#place").click()
            state(page, "stopped")
            read(page)
            page.close()
        print("Five transient identity or evidence changes blocked")
        for binding in ("reviewPermit", "reviewReadback"):
            page = fresh(browser)
            page.evaluate("name => { window[name] = undefined }", binding)
            page.locator("#place").click()
            state(page, "stopped")
            read(page)
            page.close()
        print("Both missing bindings blocked")
        page = fresh(browser)
        page.evaluate("() => { window.reviewReadback = () => new Promise(done => { window.resolveReceipt = done; document.body.dataset.waiting = 'yes' }); }")
        page.locator("#place").click()
        page.wait_for_selector('body[data-waiting="yes"]')
        page.keyboard.press("Escape")
        page.evaluate("window.resolveReceipt(true)")
        state(page, "stopped")
        assert "unverified" in page.locator("#status").inner_text()
        read(page, expected)
        page.close()
        print("Escape during delayed receipt left the write unverified")
        page = fresh(browser)
        field = page.locator("textarea").last
        field.fill("x")
        field.fill("")
        assert page.locator("#place").is_disabled() and not page.evaluate("window.reachCanClose()")
        read(page)
        page.close()
        page = fresh(browser)
        allowed = False
        page.locator("#place").click()
        state(page, "stopped")
        read(page)
        page.close()
        page = fresh(browser)
        page.evaluate("""() => {
            const original = window.reviewPermit;
            window.reviewPermit = async () => {
                const ok = await original();
                document.querySelector('#stop').click();
                return ok;
            };
        }""")
        page.locator("#place").click()
        state(page, "stopped")
        read(page)
        page.close()
        print("Restored manual field, revoked permit and Stop during permit blocked")
        page = fresh(browser)
        page.locator("textarea").last.evaluate("""e => e.addEventListener('focus', () => {
            e.value = 'Owner change';
            e.dispatchEvent(new Event('input'));
        })""")
        page.locator("#place").click()
        state(page, "edited")
        read(page, "Owner change")
        page.close()
        page = fresh(browser)
        page.evaluate("() => { window.reviewReadback = async () => false }")
        page.locator("#place").click()
        state(page, "failed")
        read(page, expected)
        assert page.locator("#place").is_disabled()
        page.close()
        print("Takeover preserved. Failed receipt never reported success")
        page = fresh(browser)
        page.locator("#place").click()
        state(page, "verified")
        read(page, expected)
        page.locator("textarea").last.fill("Keep mine")
        state(page, "edited")
        read(page, "Keep mine")
        page.close()
        print("Exact ChatGPT local placement, empty Claude, later edit preserved")
    finally:
        browser.close()
