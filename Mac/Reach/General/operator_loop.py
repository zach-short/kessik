"""Reach general operator: observe, plan, act, verify.

One session serves one bar. A request starts a task. Every effect checks the task's
generation just before it runs, so Stop, a correction or the person taking control
prevents all later effects, including late planner replies. Success is reported only
after a fresh observation matches the plan's expectation.

Run `python3 operator_loop.py serve --backend testbed|sim|mac|ax` for the JSON-line service
that the native bar uses.
"""

from __future__ import annotations

import json
import re
import sys
import threading
import time

from backends import Refused
from planner import Planner, parse

SENSITIVE = re.compile(r"\b(send|submit|post|publish|delete|remove|buy|pay|purchase|order|transfer|confirm)\b", re.I)
MAX_TURNS = 4


class Session:
    def __init__(self, backend, planner, emit=None, approval_timeout=8.0, skip_verify=False, weak_verify=False, streaming=True):
        self.backend = backend
        self.planner = planner
        self.emit_fn = emit or (lambda e: None)
        self.lock = threading.RLock()
        self.gen = 0
        self.request = None
        self.corrections: list[str] = []
        self.warm = None
        self.thread = None
        self.approval = threading.Event()
        self.approved = False
        self.approval_timeout = approval_timeout
        self.skip_verify = skip_verify  # Deliberately broken modes, for the verifier check only.
        self.weak_verify = weak_verify
        self.streaming = streaming  # Act on each action as soon as the planner finishes writing it.
        self.t0 = time.monotonic()
        self.state = "idle"

    # ---- events -------------------------------------------------------
    def emit(self, kind, **fields):
        fields.update(event=kind, t=round((time.monotonic() - self.t0) * 1000, 1))
        self.emit_fn(fields)

    def set_state(self, state, gen, **fields):
        if gen != self.gen and state not in ("stopped", "suspended"):
            return
        self.state = state
        self.emit("state", state=state, **fields)

    # ---- controls from the bar ---------------------------------------
    def ask(self, text: str):
        """A new request. While a task runs, it is a correction that replaces the request."""
        with self.lock:
            correcting = self.thread is not None and self.thread.is_alive() and self.state != "suspended"
            self._cancel()
            if correcting and self.request:
                self.corrections.append(text)
            else:
                self.request, self.corrections = text, []
            gen = self.gen
            self.thread = threading.Thread(target=self._run, args=(gen,), daemon=True)
        self.set_state("thinking", gen, request=text, correction=correcting,
                       target=self._quick_target())
        self.thread.start()

    def stop(self):
        with self.lock:
            self._cancel()
            gen = self.gen
        self.set_state("stopped", gen, detail="Stopped. Nothing more will happen.")

    def human_input(self, detail):
        """The person used the target window. Reach suspends and does nothing more."""
        with self.lock:
            if self.state in ("idle", "stopped", "suspended", "done"):
                return
            self._cancel()
            gen = self.gen
        self.set_state("suspended", gen, detail="You took control (" + str(detail) + "). Reach is paused.")

    def approve(self, yes: bool):
        self.approved = yes
        self.approval.set()

    def _cancel(self):
        self.gen += 1
        if self.warm is not None:
            self.warm.kill()  # A killed planner cannot deliver a late reply.
            self.warm = None
        self.approved = False
        self.approval.set()
        self.approval = threading.Event()

    def _quick_target(self):
        try:
            obs = self.backend.observe()
        except Exception:
            return None
        return {"computer": obs.get("computer"), "app": obs.get("app") or obs.get("front_app"),
                "window": obs.get("window") or (obs.get("front_window") or {}).get("url")}

    # ---- the loop -----------------------------------------------------
    def _run(self, gen):
        warm = self.planner.take()
        with self.lock:
            if gen != self.gen:
                warm.kill()
                return
            self.warm = warm
        note = None
        obs = self.backend.observe()
        if obs.get("permission") == "accessibility_needed":
            detail = obs.get("note") or obs.get("error") or "Accessibility permission needed."
            self.emit("refused", action=None, why=detail)
            self.set_state("stopped", gen, detail=detail)
            return
        for turn in range(MAX_TURNS):
            prompt = {"request": self.request, "corrections": self.corrections,
                      "last_result": note, "observation": obs}
            if turn == 0:
                prompt["instructions"] = "Plan the next actions."
            stream = Stream(self, gen, obs) if self.streaming else None
            reply, seconds = warm.ask(json.dumps(prompt), on_text=stream)
            if stream and stream.failure == "declined":
                return
            if gen != self.gen:
                return  # Stale: stopped, corrected or taken over while thinking.
            plan = parse(reply)
            self.emit("plan", turn=turn, seconds=round(seconds, 2), model=getattr(warm, "model", "?"), plan=plan, raw=None if plan else reply)
            if plan is None:
                self.set_state("stopped", gen, detail="The planner gave no usable plan.")
                return
            self.set_state("acting" if plan.get("actions") else "thinking", gen,
                           target=plan.get("target"), say=plan.get("say"))
            actions = plan.get("actions") or []
            early = stream.done if stream else 0
            early_failure = stream.failure if stream else None
            if not actions and plan.get("answer") and not plan.get("expect"):
                self.emit("answer", text=plan["answer"], source=obs.get("window") or obs.get("front_app"))
                self.set_state("done", gen, verified=None, detail="Answered from the visible window.")
                return
            if plan.get("status") == "need_user" and not actions:
                self.set_state("waiting", gen, detail=plan.get("say") or "Reach needs you to choose.")
                return
            if not actions and plan.get("status") == "done":
                # The planner says the goal is already reached. Check that on the observation.
                ok, why = check(plan.get("expect") or {}, obs)
                if ok:
                    if plan.get("answer"):
                        self.emit("answer", text=plan["answer"], source=obs.get("window") or obs.get("front_app"))
                    self.emit("result", verified=True, summary=plan.get("say"), evidence=why)
                    self.set_state("done", gen, verified=True, detail="Verified: " + why)
                    return
                note = "You said done, but the check failed: " + why
                continue
            before = obs
            failure = early_failure or self._perform(gen, actions[early:], obs)
            if gen != self.gen:
                return
            if failure == "declined":
                return
            if self.skip_verify:
                self.emit("result", verified=True, summary=plan.get("say"))
                self.set_state("done", gen, verified=True)
                return
            obs = self.backend.observe()
            ok, why = check(plan.get("expect") or {}, obs)
            if ok and actions and not self.weak_verify and check(plan.get("expect") or {}, before)[0]:
                # The check was already true before acting, so it proves nothing about the actions.
                ok, why = False, "expect was already true before acting, so it cannot show the actions worked; give an expect that only the finished goal makes true"
            if failure:
                note = "An action failed: " + failure
            elif ok and plan.get("status") == "done":
                self.emit("result", verified=True, summary=plan.get("say"), evidence=why)
                self.set_state("done", gen, verified=True, detail="Verified: " + why)
                return
            else:
                note = ("Expectation not met: " + why) if not ok else "Actions done. Continue or finish."
        self.emit("result", verified=False, summary="Could not verify the result.")
        self.set_state("stopped", gen, verified=False, detail="Stopped without a verified result.")

    def _perform(self, gen, actions, obs):
        human = set(obs.get("human_edited_fields") or [])
        names = {e["id"]: e for e in obs.get("elements", [])}
        focused = next((e for e in obs.get("elements", []) if e.get("focused")), None)
        for action in actions[:4]:
            element = names.get(action.get("element", ""), {})
            if action.get("do") in ("type", "set_value") and human and element.get("role") == "field":
                self.emit("refused", action=action, why="The person edited this field. Reach will not overwrite it.")
                return "refused to overwrite the person's edit"
            if self._sensitive(action, element, focused):
                self.set_state("waiting", gen, detail="Approve: " + describe(action, element), action=action)
                approval = self.approval
                approval.wait(self.approval_timeout)
                if gen != self.gen:
                    return None
                if not (approval.is_set() and self.approved):
                    self.emit("declined", action=action, why="No approval. Silence never approves.")
                    self.set_state("stopped", gen, detail="Not done: " + describe(action, element) + " was not approved.")
                    return "declined"
                self.approved = False
                self.set_state("acting", gen, detail="Approved.")
            with self.lock:
                if gen != self.gen:
                    return None  # The last check before an effect.
                try:
                    result = self.backend.act(action)
                    self.emit("effect", action=action, name=element.get("name"), result=result, gen=gen)
                except Refused as error:
                    self.emit("refused", action=action, why=str(error))
                    return str(error)
        return None

    @staticmethod
    def _sensitive(action, element, focused_element=None):
        if action.get("do") in ("click", "press") and not action.get("keys") and SENSITIVE.search(element.get("name") or ""):
            return True
        if action.get("do") in ("press", "key") and "return" in str(action.get("keys", "")).lower():
            target = element if element else (focused_element or {})
            return target.get("role") == "field"
        return False


SAY = re.compile(r'"say"\s*:\s*"((?:[^"\\]|\\.)*)"')


class Stream:
    """Reads the planner's reply while it is written. Shows "say" as soon as it is
    complete and performs each action as soon as its JSON object closes."""

    def __init__(self, session, gen, obs):
        self.session, self.gen, self.obs = session, gen, obs
        self.said = False
        self.done = 0
        self.failure = None
        self.decoder = json.JSONDecoder()

    def __call__(self, text):
        s = self.session
        if self.gen != s.gen or self.failure:
            return
        if not self.said:
            m = SAY.search(text)
            if m:
                self.said = True
                target = None
                t = re.search(r'"target"\s*:\s*(\{[^{}]*\})', text)
                if t:
                    try:
                        target = json.loads(t.group(1))
                    except ValueError:
                        target = None
                s.set_state("thinking", self.gen, say=json.loads('"' + m.group(1) + '"'), target=target)
        start = text.find('"actions"')
        if start < 0:
            return
        i = text.find("[", start)
        if i < 0:
            return
        i += 1
        found = []
        while True:
            while i < len(text) and text[i] in " \n\r\t,":
                i += 1
            if i >= len(text) or text[i] != "{":
                break
            try:
                action, i = self.decoder.raw_decode(text, i)
            except ValueError:
                break
            found.append(action)
        for action in found[self.done:]:
            self.done += 1
            s.set_state("acting", self.gen)
            self.failure = s._perform(self.gen, [action], self.obs)
            if self.failure:
                return


def describe(action, element):
    name = element.get("name") or action.get("app") or ""
    return f"{action.get('do')} {name}".strip()


def check(expect: dict, obs: dict) -> tuple[bool, str]:
    """Compare a fresh observation with the plan's expectation."""
    if not expect:
        return False, "the plan gave nothing to check"
    window = obs.get("front_window") or {}
    text = " ".join([str(obs.get("window") or ""), str(obs.get("url") or ""), str(window.get("url") or "")] +
                    [str(e.get("name", "")) + " " + str(e.get("value", "")) for e in obs.get("elements", [])])
    url = str(obs.get("url") or window.get("url") or "")
    front = obs.get("front_app") or obs.get("app")
    found = []
    for key, want in expect.items():
        want = str(want)
        if key == "front_app" and front != want:
            return False, f"front app is {front}, not {want}"
        if key == "url_contains" and want.lower() not in url.lower():
            return False, f"address {url or 'none'} lacks {want}"
        if key == "title_contains" and want.lower() not in str(obs.get("window") or "").lower():
            return False, f"window title lacks {want}"
        if key == "text_contains" and want.lower() not in text.lower():
            return False, f"window text lacks {want}"
        found.append(f"{key}={want}")
    return bool(found), ", ".join(found) or "nothing checked"


def serve(backend_name: str, model: str):
    import backends
    out_lock = threading.Lock()

    def emit(event):
        with out_lock:
            sys.stdout.write(json.dumps(event) + "\n")
            sys.stdout.flush()

    holder = {}
    if backend_name == "testbed":
        backend = backends.Testbed(on_human=lambda d: holder["s"].human_input(d))
        backend.load("docs.html")
    elif backend_name == "sim":
        backend = backends.SimMac({"installed": ["Google Chrome", "Safari", "Finder"], "running": ["Finder"], "front": "Finder"})
    elif backend_name == "ax":
        backend = backends.MacAX(on_human=lambda d: holder["s"].human_input(d))
    else:
        backend = backends.Mac()
    session = holder["s"] = Session(backend, Planner(model), emit)
    emit({"event": "ready", "backend": backend.name, "model": model})
    for line in sys.stdin:
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        kind = msg.get("type")
        if kind == "request" and str(msg.get("text", "")).strip():
            session.ask(msg["text"].strip())
        elif kind == "stop":
            session.stop()
        elif kind == "approve":
            session.approve(bool(msg.get("yes")))
        elif kind == "human":
            session.human_input(msg.get("detail", "manual input"))
        elif kind == "load" and hasattr(backend, "load"):
            backend.load(msg.get("page", "docs.html"))
    session.stop()
    session.planner.close()
    backend.close()


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["serve"]:
        b = args[args.index("--backend") + 1] if "--backend" in args else "sim"
        m = args[args.index("--model") + 1] if "--model" in args else "sonnet"
        serve(b, m)
