"""Where the operator's actions go.

Testbed: a disposable window that this code starts (real effects, own window only).
SimMac: a simulated Mac for dry runs. Actions change a model of the apps, nothing else.
Mac: the real Mac through LaunchServices. It refuses every app that is not on an
explicit allow list, and the list is empty unless the owner sets REACH_ALLOW_APPS.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import threading
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
TESTBED = next((p for p in (os.path.join(HERE, "testbed"), os.path.join(HERE, "..", "build", "general", "testbed"))
                if os.path.isfile(p) and os.access(p, os.X_OK)), os.path.join(HERE, "testbed"))


class Refused(Exception):
    pass


class Testbed:
    name = "Reach testbed window"

    def __init__(self, on_human=None):
        self.proc = subprocess.Popen([TESTBED], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        assert json.loads(self.proc.stdout.readline()).get("event") == "ready"
        self.on_human = on_human
        self.lock = threading.Lock()
        self.n = 0
        self.waiting: dict[int, tuple[threading.Event, list]] = {}
        self.elements: dict[str, dict] = {}
        self.human_seen = 0
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.proc.stdout:
            try:
                packet = json.loads(line)
            except ValueError:
                continue
            if packet.get("event") == "human_input":
                if self.on_human:  # Never block the reader: an effect may be waiting on it.
                    threading.Thread(target=self.on_human, args=(packet.get("detail"),), daemon=True).start()
                continue
            slot = self.waiting.pop(packet.get("reply"), None)
            if slot:
                slot[1].append(packet)
                slot[0].set()

    def call(self, **cmd) -> dict:
        with self.lock:
            self.n += 1
            cmd["id"] = self.n
            done, box = threading.Event(), []
            self.waiting[self.n] = (done, box)
            self.proc.stdin.write(json.dumps(cmd) + "\n")
            self.proc.stdin.flush()
        done.wait(10)
        return box[0] if box else {"ok": False, "error": "timeout"}

    def load(self, page: str):
        return self.call(cmd="load", file=os.path.join(HERE, "fixtures", page))

    def observe(self) -> dict:
        page = self.call(cmd="observe")
        self.elements = {e["id"]: e for e in page.get("elements", [])}
        self.human_seen = len(page.get("human", []))
        human = {h.split(":", 1)[1] for h in page.get("human", []) if h.startswith("input:")}
        return {"computer": "this Mac", "app": self.name, "window": page.get("title"),
                "url": page.get("url", "").rsplit("/", 1)[-1], "human_edited_fields": sorted(human),
                "elements": page.get("elements", [])}

    def act(self, action: dict) -> dict:
        kind = action.get("do")
        if kind in ("open_url", "open_app"):
            raise Refused("The testbed run allows effects only inside the testbed window.")
        element = self.elements.get(action.get("element", ""))
        if kind == "click":
            if not element:
                raise Refused("No element " + str(action.get("element")) + " in the last observation.")
            reply = self.call(cmd="click", x=element["x"], y=element["y"], human_seen=self.human_seen)
            if reply.get("hit") == "human":
                raise Refused("The person used this window. Reach did not act.")
            return {"hit": reply.get("hit"), "dropped": reply.get("dropped", False)}
        if kind == "type":
            if element and self.call(cmd="click", x=element["x"], y=element["y"], human_seen=self.human_seen).get("hit") == "human":
                raise Refused("The person used this window. Reach did not act.")
            reply = self.call(cmd="type", text=str(action.get("text", "")), human_seen=self.human_seen)
            if reply.get("human"):
                raise Refused("The person used this window. Reach did not act.")
            return {"typed": reply.get("ok")}
        if kind == "press":
            raise Refused("Key presses are not supported in the testbed.")
        raise Refused("Unknown action " + str(kind))

    def probe(self, expr: str):
        return json.loads(self.call(cmd="probe", expr=expr).get("value", "null"))

    def close(self):
        try:
            self.call(cmd="quit")
        except (BrokenPipeError, OSError):
            pass
        self.proc.wait(5)


def _host(url: str) -> str:
    return urllib.parse.urlparse(url).netloc.lower()


BROWSERS = {"Google Chrome", "Safari", "Firefox", "Arc", "Microsoft Edge"}


class SimMac:
    """A model of this Mac's apps. Dry runs change only this model."""

    name = "simulated Mac"

    def __init__(self, world: dict):
        self.installed = set(world["installed"])
        self.running = list(world["running"])
        self.front = world["front"]
        self.default_browser = world.get("default_browser", "Safari")
        self.tabs: dict[str, str] = {app: "about:blank" for app in self.running if app in BROWSERS}
        self.address: dict[str, str | None] = {}
        self.log: list[str] = []

    def observe(self) -> dict:
        window = None
        if self.front in BROWSERS:
            window = {"url": self.tabs.get(self.front, "about:blank")}
        return {"computer": "this Mac (dry run)", "front_app": self.front, "front_window": window,
                "running_apps": self.running, "installed_apps": sorted(self.installed),
                "default_browser": self.default_browser, "elements": []}

    def _launch(self, app: str):
        if app not in self.installed:
            raise Refused(app + " is not installed.")
        if app not in self.running:
            self.running.append(app)
            self.log.append("launch " + app)
            if app in BROWSERS:
                self.tabs[app] = "about:blank"
        self.front = app

    def act(self, action: dict) -> dict:
        kind = action.get("do")
        app = action.get("app") or self.front
        if kind == "open_url":
            url = str(action.get("url", ""))
            if not url.startswith(("https://", "http://")):
                raise Refused("Only web URLs.")
            app = app if app in BROWSERS else self.default_browser
            self._launch(app)
            self.tabs[app] = url
            self.log.append(f"open {url} in {app}")
            return {"front": app}
        if kind == "open_app":
            self._launch(app)
            return {"front": app}
        if kind == "press" and self.front in BROWSERS:
            keys = str(action.get("keys", "")).lower()
            if keys in ("cmd+l", "cmd+t"):
                self.address[self.front] = ""
                return {"address_bar": True}
            if keys == "return" and self.address.get(self.front) is not None:
                text = self.address.pop(self.front)
                url = text if re.match(r"^https?://", text) else (
                    "https://" + text if re.match(r"^[\w.-]+\.\w{2,}(/|$)", text)
                    else "https://www.google.com/search?q=" + urllib.parse.quote_plus(text))
                self.tabs[self.front] = url
                return {"navigated": url}
        if kind == "type" and self.address.get(self.front) is not None:
            self.address[self.front] += str(action.get("text", ""))
            return {"typed": True}
        raise Refused(f"The dry run cannot do {kind} here.")

    def close(self):
        pass


class Mac:
    """Real LaunchServices effects, limited to the apps the owner allows."""

    name = "this Mac"

    def __init__(self):
        self.allowed = {a.strip() for a in os.environ.get("REACH_ALLOW_APPS", "").split(",") if a.strip()}
        self.profile = os.environ.get("REACH_CHROME_PROFILE")
        self.port = int(os.environ.get("REACH_CHROME_PORT", "9333"))

    def isolated_chrome(self) -> dict | None:
        """The isolated Chrome instance reports its tabs on a local port. No permission needed.
        Only the instance Reach started with its own profile has this port open."""
        if not self.profile:
            return None
        import urllib.request
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{self.port}/json", timeout=0.5) as r:
                tabs = [t for t in json.load(r) if t.get("type") == "page"]
        except (OSError, ValueError):
            return None
        return {"url": tabs[0].get("url"), "title": tabs[0].get("title")} if tabs else None

    def observe(self) -> dict:
        asn = subprocess.run(["lsappinfo", "front"], capture_output=True, text=True).stdout.strip()
        info = subprocess.run(["lsappinfo", "info", "-only", "name", asn], capture_output=True, text=True).stdout
        found = re.match(r'\s*"([^"]*)"', info)
        front = found.group(1) if found else None
        chrome = self.isolated_chrome()
        return {"computer": "this Mac", "front_app": front, "elements": [], "front_window": chrome,
                "window": chrome and chrome.get("title"), "url": chrome and chrome.get("url"),
                "note": None if chrome else "Window titles and page addresses need Accessibility or Automation access."}

    def act(self, action: dict) -> dict:
        app = action.get("app")
        if app not in self.allowed:
            raise Refused(f"{app} is not on the owner's allow list for real runs.")
        if action.get("do") == "open_url":
            url = str(action["url"])
            if app == "Google Chrome" and self.profile:
                cmd = ["open", "-na", app, "--args", "--user-data-dir=" + self.profile,
                       f"--remote-debugging-port={self.port}", "--no-first-run", url]
            else:
                cmd = ["open", "-a", app, url]
            subprocess.run(cmd, check=True)
            return {"command": cmd}
        if action.get("do") == "open_app":
            subprocess.run(["open", "-a", app], check=True)
            return {"command": ["open", "-a", app]}
        raise Refused("Real input events need Accessibility access, which this process does not have.")

    def close(self):
        pass


from ax_backend import MacAX  # noqa: E402, F401

BACKENDS = {
    "testbed": Testbed,
    "sim": SimMac,
    "mac": Mac,
    "ax": MacAX,
}
