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

TRAILING_INCOMPLETE = {
    "the", "a", "an", "to", "of", "in", "on", "at", "for", "with", "about",
    "from", "by", "into", "and", "or", "but", "that", "this", "my", "our",
    "your", "is", "are", "was", "were", "be", "um", "uh", "like", "please",
    "actually", "instead", "wait", "no", "not", "never", "sorry", "rather",
}

GENERIC_VERBS = {
    "open", "go", "find", "show", "click", "press", "type", "write", "send",
    "make", "get", "look", "search", "switch", "bring", "read", "tell", "check",
    "start", "launch", "run", "close", "delete", "remove", "put", "set", "select",
    "which", "what", "who", "where", "when", "how", "can", "could", "would", "please",
}

CORRECTION_CUES = {
    "actually", "instead", "wait", "no", "nope", "never", "nevermind", "sorry",
    "scratch", "cancel", "stop", "rather", "wrong", "not", "or", "but", "except",
    "and", "also", "then",
}

POLITE_FILLERS = {"please", "thanks", "thank", "you", "now", "okay", "ok"}


def normalize_words(text: str) -> list[str]:
    return re.findall(r"[a-z0-9]+", (text or "").lower())


def is_speculatable(text: str) -> bool:
    """True when a partial transcript has enough substance to start speculative planning."""
    words = normalize_words(text)
    if len(words) < 2:
        return False
    if words[-1] in TRAILING_INCOMPLETE:
        return False
    return any(w not in TRAILING_INCOMPLETE and w not in GENERIC_VERBS for w in words)


def partial_relation(spec_text: str, new_text: str, obs: dict | None = None) -> str:
    """Compare a new partial or final utterance against the currently speculated partial.

    Returns:
      - 'same': identical normalized words (or only trailing politeness words added)
      - 'extends': clean suffix addition with no correction cues and no newly named visible element
      - 'changed': prefix diverged, words removed, correction cue added, or another visible element named
    """
    old = normalize_words(spec_text)
    new = normalize_words(new_text)
    if new == old:
        return "same"
    if len(new) < len(old) or new[:len(old)] != old:
        return "changed"
    suffix = new[len(old):]
    if all(w in POLITE_FILLERS for w in suffix):
        return "same"
    if any(w in CORRECTION_CUES for w in suffix):
        return "changed"
    if obs:
        old_set = set(old)
        suffix_set = set(suffix)
        for el in obs.get("elements") or []:
            el_words = [w for w in normalize_words(el.get("name") or "") if len(w) >= 3 and w not in TRAILING_INCOMPLETE]
            if any(w in suffix_set and w not in old_set for w in el_words):
                return "changed"
    return "extends"


def is_plan_compatible(spec_text: str, final_text: str, plan: dict | None, obs: dict | None) -> bool:
    """Safe speculation rule:
    - Exact match ('same'): always compatible (the planner saw the final request).
    - Clean suffix extension ('extends'): compatible ONLY if the speculative plan is a
      non-sensitive navigation step with status 'continue' (e.g. opening a container/folder
      before Turn 1 acts on the full committed request). Never promotes 'done', 'type',
      'press', 'answer', or sensitive actions when additional words arrived after speculation.
    - 'changed' or missing plan: never compatible (must discard with zero effects and replan).
    """
    if not isinstance(plan, dict):
        return False
    rel = partial_relation(spec_text, final_text, obs)
    if rel == "same":
        return True
    if rel != "extends":
        return False
    actions = plan.get("actions") or []
    if plan.get("status") != "continue" or not actions or plan.get("answer"):
        return False
    names = {e["id"]: e for e in (obs or {}).get("elements", [])}
    for action in actions:
        if action.get("do") not in ("click", "open_app", "open_url"):
            return False
        element = names.get(action.get("element", ""), {})
        if Session._sensitive(action, element):
            return False
    return True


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
        self.speculative = False
        self.spec_text: str | None = None
        self.latest_partial: str | None = None
        self.spec_plan: dict | None = None
        self.spec_obs: dict | None = None
        self.stream_committed = False
        self.commit_event = threading.Event()
        self.commit_event.set()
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
    def ask(self, text: str, correcting_allowed: bool = True):
        """A new request. While a task runs, it is a correction that replaces the request."""
        with self.lock:
            correcting = (correcting_allowed and not self.speculative and self.thread is not None
                          and self.thread.is_alive() and self.state not in ("idle", "done", "stopped", "suspended", "listening"))
            self._cancel()
            if correcting and self.request:
                self.corrections.append(text)
            else:
                self.request, self.corrections = text, []
            gen = self.gen
            self.thread = threading.Thread(target=self._run, args=(gen, False), daemon=True)
        self.set_state("thinking", gen, request=text, correction=correcting,
                       speculative=False, target=self._quick_target())
        self.thread.start()

    def partial(self, text: str):
        """A dictation partial result. May observe and plan speculatively, never executes effects."""
        text = str(text or "").strip()
        if not text:
            return
        if hasattr(self.planner, "refill"):
            threading.Thread(target=self.planner.refill, daemon=True).start()
        discard_info = None
        start_thread = None
        spec_started = False
        with self.lock:
            committed_running = (not self.speculative and self.thread is not None
                                 and self.thread.is_alive()
                                 and self.state not in ("idle", "done", "stopped", "suspended"))
            if committed_running:
                return
            self.latest_partial = text
            if self.speculative and self.spec_text is not None:
                rel = partial_relation(self.spec_text, text, self.spec_obs)
                if rel == "same":
                    return
                if rel == "extends":
                    if self.spec_plan is None or is_plan_compatible(self.spec_text, text, self.spec_plan, self.spec_obs):
                        gen = self.gen
                        self.emit("partial", text=text, kept_speculative=True, gen=gen)
                        return
                # Divergence, change of mind, or incompatible ready speculative plan: discard before any effect.
                discard_info = (self.gen, self.spec_text, rel if rel == "changed" else "incompatible_extension")
                self._cancel()
                self.latest_partial = text
            if is_speculatable(text):
                if discard_info is None:
                    self._cancel()
                self.request = text
                self.corrections = []
                self.speculative = True
                self.spec_text = text
                self.latest_partial = text
                self.spec_plan = None
                self.spec_obs = None
                self.stream_committed = False
                self.commit_event = threading.Event()
                gen = self.gen
                self.thread = threading.Thread(target=self._run, args=(gen, True), daemon=True)
                start_thread = self.thread
                spec_started = True
            else:
                gen = self.gen
        if discard_info is not None:
            self.emit("speculative_discarded", old_gen=discard_info[0], old_text=discard_info[1],
                      new_text=text, reason=discard_info[2])
        if spec_started:
            self.set_state("listening", gen, partial=text, speculative=True, target=self._quick_target())
            start_thread.start()
        else:
            self.set_state("listening", gen, partial=text, speculative=False, target=self._quick_target())

    def commit(self, text: str):
        """End of utterance (silence timeout, isFinal, or Return). Promotes compatible speculation or replans."""
        text = str(text or "").strip()
        if not text:
            return
        discard_info = None
        promoted_info = None
        with self.lock:
            if (self.speculative and self.spec_text is not None
                    and self.thread is not None and self.thread.is_alive()):
                rel = partial_relation(self.spec_text, text, self.spec_obs)
                incompatible_ready = (self.spec_plan is not None
                                      and not is_plan_compatible(self.spec_text, text, self.spec_plan, self.spec_obs))
                if rel == "changed" or incompatible_ready:
                    discard_info = (self.gen, self.spec_text, "changed" if rel == "changed" else "incompatible_plan")
                    self._cancel()
                else:
                    self.request = text
                    self.speculative = False
                    self.stream_committed = (rel == "same")
                    promoted_info = (self.gen, self.spec_text, rel)
                    self.commit_event.set()
        if promoted_info is not None:
            gen, spec_text, rel = promoted_info
            self.emit("commit", text=text, promoted=True, relation=rel, spec_text=spec_text, gen=gen)
            self.set_state("thinking", gen, request=text, speculative=False)
            return
        if discard_info is not None:
            self.emit("speculative_discarded", old_gen=discard_info[0], old_text=discard_info[1],
                      new_text=text, reason=discard_info[2])
        self.emit("commit", text=text, promoted=False, gen=self.gen)
        self.ask(text, correcting_allowed=(discard_info is None))

    def cancel_speculative(self):
        """Discard any in-flight speculative plan without disturbing a committed task."""
        old_info = None
        with self.lock:
            if not self.speculative and self.state != "listening":
                return
            if self.spec_text is not None:
                old_info = (self.gen, self.spec_text)
            self._cancel()
            gen = self.gen
        if old_info is not None:
            self.emit("speculative_discarded", old_gen=old_info[0], old_text=old_info[1],
                      new_text="", reason="canceled")
        self.set_state("idle", gen, detail="", speculative=False)

    def stop(self):
        with self.lock:
            self._cancel()
            gen = self.gen
        self.set_state("stopped", gen, detail="Stopped. Nothing more will happen.", speculative=False)

    def human_input(self, detail):
        """The person used the target window. Reach suspends and does nothing more."""
        with self.lock:
            if self.state in ("idle", "stopped", "suspended", "done"):
                return
            self._cancel()
            gen = self.gen
        self.set_state("suspended", gen, detail="You took control (" + str(detail) + "). Reach is paused.", speculative=False)

    def approve(self, yes: bool):
        self.approved = yes
        self.approval.set()

    def _cancel(self):
        was_spec = self.speculative
        self.gen += 1
        if self.warm is not None:
            self.warm.kill()  # A killed planner cannot deliver a late reply.
            self.warm = None
        if was_spec:
            self.request = None
            self.corrections = []
        self.speculative = False
        self.spec_text = None
        self.latest_partial = None
        self.spec_plan = None
        self.spec_obs = None
        self.stream_committed = False
        self.commit_event.set()
        self.commit_event = threading.Event()
        self.commit_event.set()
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
    def _run(self, gen, speculative_start=False):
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
        with self.lock:
            if gen != self.gen:
                return
            if speculative_start:
                self.spec_obs = obs
        turn = 0
        while turn < MAX_TURNS:
            with self.lock:
                if gen != self.gen:
                    return
                # If commit arrived before Turn 0 even sent its prompt, run Turn 0 directly as committed.
                if turn == 0 and speculative_start and not self.speculative:
                    speculative_start = False
                    self.stream_committed = True
                is_spec_turn = (turn == 0 and speculative_start)
                req = self.spec_text if (is_spec_turn and self.spec_text) else self.request
                corrections = list(self.corrections)
            prompt = {"request": req, "corrections": corrections,
                      "last_result": note, "observation": obs}
            if turn == 0:
                prompt["instructions"] = "Plan the next actions."
            stream = Stream(self, gen, obs, speculative_turn=is_spec_turn) if self.streaming else None
            reply, seconds = warm.ask(json.dumps(prompt), on_text=stream)
            if stream and stream.failure == "declined":
                return
            if gen != self.gen:
                return  # Stale: stopped, corrected, discarded or taken over while thinking.
            plan = parse(reply)
            with self.lock:
                still_spec = self.speculative and gen == self.gen
            self.emit("plan", turn=turn, seconds=round(seconds, 2), model=getattr(warm, "model", "?"),
                      plan=plan, raw=None if plan else reply, speculative=still_spec)
            if is_spec_turn:
                with self.lock:
                    if gen != self.gen:
                        return
                    self.spec_plan = plan
                    still_spec = self.speculative
                    commit_ev = self.commit_event
                    spec_text = self.spec_text or req
                    latest = self.latest_partial
                if still_spec:
                    if plan is not None:
                        self.set_state("listening", gen, target=plan.get("target"), say=plan.get("say"),
                                       goal=plan.get("say"), speculative=True, ready=True, partial=latest)
                    commit_ev.wait()
                    if gen != self.gen:
                        return  # Stopped, canceled, taken over, or discarded on change-of-mind.
                with self.lock:
                    if gen != self.gen:
                        return
                    final_text = self.request
                early = stream.done if stream else 0
                if early == 0 and not is_plan_compatible(spec_text, final_text, plan, obs):
                    # Discard speculative plan before any effect and replan cleanly on the committed text.
                    self.emit("speculative_discarded", old_gen=gen, old_text=spec_text,
                              new_text=final_text, reason="incompatible_plan")
                    warm.kill()
                    warm = self.planner.take()
                    with self.lock:
                        if gen != self.gen:
                            warm.kill()
                            return
                        self.warm = warm
                        self.spec_plan = None
                        self.spec_obs = None
                        self.stream_committed = True
                    speculative_start = False
                    obs = self.backend.observe()
                    note = None
                    continue
                speculative_start = False
                self.emit("speculative_promoted", gen=gen, spec_text=spec_text,
                          final_text=final_text, already_streamed=early)
            if plan is None:
                self.set_state("stopped", gen, detail="The planner gave no usable plan.", speculative=False)
                return
            self.set_state("acting" if plan.get("actions") else "thinking", gen,
                           target=plan.get("target"), say=plan.get("say"), speculative=False)
            actions = plan.get("actions") or []
            early = stream.done if stream else 0
            early_failure = stream.failure if stream else None
            if not actions and plan.get("answer") and not plan.get("expect"):
                self.emit("answer", text=plan["answer"], source=obs.get("window") or obs.get("front_app"))
                self.set_state("done", gen, verified=None, detail="Answered from the visible window.", speculative=False)
                return
            if plan.get("status") == "need_user" and not actions:
                self.set_state("waiting", gen, detail=plan.get("say") or "Reach needs you to choose.", speculative=False)
                return
            if not actions and plan.get("status") == "done":
                # The planner says the goal is already reached. Check that on the observation.
                ok, why = check(plan.get("expect") or {}, obs)
                if ok:
                    if plan.get("answer"):
                        self.emit("answer", text=plan["answer"], source=obs.get("window") or obs.get("front_app"))
                    self.emit("result", verified=True, summary=plan.get("say"), evidence=why)
                    self.set_state("done", gen, verified=True, detail="Verified: " + why, speculative=False)
                    return
                note = "You said done, but the check failed: " + why
                turn += 1
                continue
            before = obs
            failure = early_failure or self._perform(gen, actions[early:], obs)
            if gen != self.gen:
                return
            if failure == "declined":
                return
            if self.skip_verify:
                self.emit("result", verified=True, summary=plan.get("say"))
                self.set_state("done", gen, verified=True, speculative=False)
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
                self.set_state("done", gen, verified=True, detail="Verified: " + why, speculative=False)
                return
            else:
                note = ("Expectation not met: " + why) if not ok else "Actions done. Continue or finish."
            turn += 1
        self.emit("result", verified=False, summary="Could not verify the result.")
        self.set_state("stopped", gen, verified=False, detail="Stopped without a verified result.", speculative=False)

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
                if gen != self.gen or self.speculative:
                    return None  # The last check before an effect: never act if stale or speculative.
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
    complete and performs each action as soon as its JSON object closes (never while speculative)."""

    def __init__(self, session, gen, obs, speculative_turn=False):
        self.session, self.gen, self.obs = session, gen, obs
        self.speculative_turn = speculative_turn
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
                say_text = json.loads('"' + m.group(1) + '"')
                with s.lock:
                    is_spec = s.speculative and self.gen == s.gen
                    partial = s.latest_partial
                if is_spec:
                    s.set_state("listening", self.gen, say=say_text, goal=say_text,
                                target=target, speculative=True, partial=partial)
                else:
                    s.set_state("thinking", self.gen, say=say_text, target=target, speculative=False)
        with s.lock:
            if self.gen != s.gen:
                return
            if s.speculative or (self.speculative_turn and not s.stream_committed):
                return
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
            s.set_state("acting", self.gen, speculative=False)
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
        elif kind == "partial" and str(msg.get("text", "")).strip():
            session.partial(msg["text"].strip())
        elif kind == "commit" and str(msg.get("text", "")).strip():
            session.commit(msg["text"].strip())
        elif kind == "cancel_speculative":
            session.cancel_speculative()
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
