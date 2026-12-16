"""Unit tests for Reach's Mac Accessibility backend (MacAX).

Covers:
1. Element-list conversion from recorded AX fixtures (roles, labels, values,
   enabled, frames, stable IDs, dedup, hidden/zero-size filtering, password redaction).
2. Permission-missing path (AXIsProcessTrusted == False in fake layer, Session, and
   against the real compiled Swift ax_helper binary when untrusted).
3. Allowlist enforcement (REACH_ALLOW_APPS empty by default; frontmost & named apps).
4. AX actions (press, set_value, type, focus, scroll, keyboard input) via fake AX layer.
5. Takeover detection & refusal (focus change, value change, app switch), human-edited
   field preservation across late speech, generation lock under Stop/correction/takeover,
   and sensitive-action approval (Send/Delete/Return in a text field).
"""

from __future__ import annotations

import copy
import json
import os
import subprocess
import sys
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import ax_backend  # noqa: E402
import backends  # noqa: E402
from operator_loop import Session  # noqa: E402
from planner import Replay  # noqa: E402

FIXTURES = os.path.join(HERE, "fixtures", "ax")


def load_fixture(name: str) -> dict:
    with open(os.path.join(FIXTURES, name), encoding="utf-8") as f:
        return json.load(f)


class FakeAXClient:
    """In-memory fake Accessibility layer modeling live AX state & takeover checks."""

    def __init__(self, fixture: dict | None = None, trusted: bool = True):
        self.trusted = trusted
        self.fixture = copy.deepcopy(fixture) if fixture else None
        self.front_app = fixture["app"] if fixture else "Finder"
        self.obs_id = 0
        self.observe_calls = 0
        self.act_log: list[dict] = []
        self._baseline_focused: int | None = None
        self._baseline_values: dict[int, str] = {}
        self._baseline_app: str | None = None
        self.on_before_act = None  # Optional test hook invoked inside act() before mutation.

    def _index_nodes(self, tree: dict | None) -> dict[int, dict]:
        out: dict[int, dict] = {}

        def walk(node: dict):
            if not isinstance(node, dict):
                return
            if "node_id" in node:
                out[int(node["node_id"])] = node
            for child in node.get("children") or []:
                walk(child)

        if tree:
            walk(tree)
        return out

    def _current_focused(self) -> int | None:
        if not self.fixture:
            return None
        for nid, node in self._index_nodes(self.fixture.get("tree")).items():
            if node.get("focused"):
                return nid
        return None

    def _current_values(self) -> dict[int, str]:
        if not self.fixture:
            return {}
        vals = {}
        for nid, node in self._index_nodes(self.fixture.get("tree")).items():
            if node.get("ax_subrole") == "AXSecureTextField":
                continue
            if node.get("ax_role") in ("AXTextField", "AXTextArea", "AXComboBox", "AXSearchField") or node.get("value_settable"):
                vals[nid] = str(node.get("value", ""))
        return vals

    # ---- Simulated human interventions between observe() and act() ----
    def human_focus(self, node_id: int):
        nodes = self._index_nodes(self.fixture["tree"])
        for nid, node in nodes.items():
            node["focused"] = (nid == node_id)

    def human_type(self, node_id: int, value: str):
        nodes = self._index_nodes(self.fixture["tree"])
        self.human_focus(node_id)
        nodes[node_id]["value"] = value

    def human_switch_app(self, app_name: str):
        self.front_app = app_name

    # ---- AXClient protocol ----
    def is_trusted(self) -> bool:
        return self.trusted

    def observe(self, app: str | None = None, allowed_apps: list[str] | None = None) -> dict:
        self.observe_calls += 1
        if not self.trusted:
            return {"ok": False, "trusted": False, "error_code": "permission_needed", "error": ax_backend.PERMISSION_NEEDED_MSG}
        if not self.fixture:
            return {"ok": False, "trusted": True, "error": "No fixture loaded."}
        target = app or self.front_app
        if allowed_apps is not None and target.lower() not in {a.lower() for a in allowed_apps}:
            return {"ok": False, "trusted": True, "error_code": "app_not_allowed", "app": target,
                    "error": f"{target} is not on the owner's allow list."}
        if target.lower() != self.fixture["app"].lower():
            return {"ok": False, "trusted": True, "error_code": "app_not_running", "error": f"App '{target}' is not running."}
        self.obs_id += 1
        self._baseline_focused = self._current_focused()
        self._baseline_values = self._current_values()
        self._baseline_app = self.front_app
        return {
            "ok": True,
            "trusted": True,
            "obs_id": self.obs_id,
            "app": self.fixture["app"],
            "pid": self.fixture.get("pid", 1000),
            "window": self.fixture.get("window"),
            "url": self.fixture.get("url"),
            "focused_node_id": self._baseline_focused,
            "tree": copy.deepcopy(self.fixture["tree"]),
        }

    def act(
        self,
        obs_id: int,
        node_id: int | None,
        action: str,
        params: dict | None = None,
        expected_app: str | None = None,
    ) -> dict:
        params = params or {}
        if not self.trusted:
            return {"ok": False, "trusted": False, "error_code": "permission_needed", "error": ax_backend.PERMISSION_NEEDED_MSG}
        if obs_id != self.obs_id:
            return {"ok": False, "error_code": "stale_observation", "error": "Observation is stale."}
        if self.on_before_act:
            self.on_before_act(action, node_id, params)

        # Atomic takeover check mirroring AXHelper.swift.
        if self._baseline_app and self.front_app != self._baseline_app:
            return {"ok": False, "takeover": True, "detail": f"switched app to {self.front_app}", "changed_nodes": []}

        live_values = self._current_values()
        changed_nodes = [nid for nid, old in self._baseline_values.items() if live_values.get(nid) != old]
        if changed_nodes:
            nodes = self._index_nodes(self.fixture["tree"])
            names = ", ".join(
                nodes[n].get("description") or nodes[n].get("title") or nodes[n].get("placeholder") or f"node {n}"
                for n in changed_nodes
            )
            return {"ok": False, "takeover": True, "detail": f"value changed in {names}", "changed_nodes": changed_nodes}

        live_focused = self._current_focused()
        if live_focused != self._baseline_focused:
            return {"ok": False, "takeover": True, "detail": f"focus moved to node {live_focused}", "changed_nodes": []}

        nodes = self._index_nodes(self.fixture["tree"])
        node = nodes.get(node_id) if node_id is not None else None

        if action == "press":
            if node is None:
                return {"ok": False, "error": "Unknown node_id."}
            self.act_log.append({"action": "press", "node_id": node_id, "title": node.get("title") or node.get("description")})
            if (node.get("title") or "") == "Save note":
                self.fixture["window"] = "Notes - Saved"
            self._baseline_focused = self._current_focused()
            self._baseline_values = self._current_values()
            return {"ok": True, "action": "press", "ax_action": "AXPress"}

        if action == "focus":
            if node is None:
                return {"ok": False, "error": "Unknown node_id."}
            for nid, n in nodes.items():
                n["focused"] = (nid == node_id)
            self.act_log.append({"action": "focus", "node_id": node_id})
            self._baseline_focused = self._current_focused()
            return {"ok": True, "action": "focus"}

        if action == "set_value":
            if node is None:
                return {"ok": False, "error": "Unknown node_id."}
            for nid, n in nodes.items():
                n["focused"] = (nid == node_id)
            node["value"] = params.get("value", "")
            self.act_log.append({"action": "set_value", "node_id": node_id, "value": node["value"]})
            self._baseline_focused = self._current_focused()
            self._baseline_values = self._current_values()
            return {"ok": True, "action": "set_value", "new_value": str(node["value"])}

        if action == "type":
            target = node or nodes.get(self._current_focused())
            if target is not None:
                for nid, n in nodes.items():
                    n["focused"] = (nid == target["node_id"])
                target["value"] = str(target.get("value", "")) + str(params.get("text", ""))
                new_val = str(target["value"])
            else:
                new_val = ""
            self.act_log.append({"action": "type", "node_id": node_id, "text": params.get("text", "")})
            self._baseline_focused = self._current_focused()
            self._baseline_values = self._current_values()
            return {"ok": True, "action": "type", "new_value": new_val}

        if action == "scroll":
            if node is None:
                return {"ok": False, "error": "Unknown node_id."}
            self.act_log.append({"action": "scroll", "node_id": node_id,
                                 "direction": params.get("direction"), "amount": params.get("amount")})
            return {"ok": True, "action": "scroll", "direction": params.get("direction"), "amount": params.get("amount")}

        if action == "key":
            if node is not None:
                for nid, n in nodes.items():
                    n["focused"] = (nid == node_id)
            self.act_log.append({"action": "key", "node_id": node_id, "keys": params.get("keys")})
            self._baseline_focused = self._current_focused()
            return {"ok": True, "action": "key", "keys": params.get("keys")}

        return {"ok": False, "error": f"Unknown action {action}"}

    def close(self):
        pass


class TestAXConversion(unittest.TestCase):
    def test_notes_fixture_conversion_fields_and_filtering(self):
        fixture = load_fixture("notes_window.json")
        elements, mapping = ax_backend.convert_ax_tree(fixture["tree"])

        # Deterministic stable IDs within an observation.
        elements_again, mapping_again = ax_backend.convert_ax_tree(fixture["tree"])
        self.assertEqual(elements, elements_again)
        self.assertEqual(mapping, mapping_again)
        self.assertEqual([e["id"] for e in elements], [f"e{i}" for i in range(1, len(elements) + 1)])

        # Every emitted element has required planner fields and valid node mapping.
        for el in elements:
            self.assertIn("id", el)
            self.assertIn("role", el)
            self.assertIn("name", el)
            self.assertIn("enabled", el)
            self.assertIn("frame", el)
            self.assertEqual(set(el["frame"].keys()), {"x", "y", "w", "h"})
            self.assertIn("x", el)
            self.assertIn("y", el)
            self.assertIn(el["id"], mapping)

        by_name = {e["name"]: e for e in elements}
        # Roles normalized to planner vocabulary.
        self.assertEqual(by_name["New Note"]["role"], "button")
        self.assertEqual(by_name["Delete"]["role"], "button")
        self.assertEqual(by_name["Search"]["role"], "field")
        self.assertEqual(by_name["Note body"]["role"], "field")
        self.assertEqual(by_name["Note body"]["value"], "Delivery on Thursday")
        self.assertTrue(by_name["Note body"].get("focused"))
        self.assertEqual(by_name["Notes list"]["role"], "scroll")
        self.assertEqual(by_name["Crew notes"]["role"], "text")

        # Disabled state preserved.
        self.assertFalse(by_name["Share"]["enabled"])
        self.assertTrue(by_name["Save note"]["enabled"])

        # Hidden and zero-sized nodes excluded.
        self.assertNotIn("Hidden debug", by_name)
        self.assertNotIn("Zero-size spacer", by_name)

        # Redundant static text child inside "Save note" button deduplicated.
        save_items = [e for e in elements if e["name"] == "Save note"]
        self.assertEqual(len(save_items), 1)
        self.assertEqual(save_items[0]["role"], "button")

    def test_compose_fixture_redacts_password_and_maps_roles(self):
        fixture = load_fixture("compose_and_login_window.json")
        elements, _ = ax_backend.convert_ax_tree(fixture["tree"])
        by_name = {e["name"]: e for e in elements}

        # Secure text field NEVER exposes password value.
        pwd = by_name["Account password"]
        self.assertEqual(pwd["role"], "field")
        self.assertTrue(pwd.get("secure"))
        self.assertNotIn("value", pwd)
        self.assertNotIn("super-secret-123", json.dumps(elements))

        # Specialized roles & label fallbacks.
        self.assertEqual(by_name["Inbox"]["role"], "tab")
        self.assertEqual(by_name["To"]["role"], "field")
        self.assertEqual(by_name["To"]["value"], "Dana")
        self.assertEqual(by_name["Priority"]["role"], "menu")
        self.assertEqual(by_name["Priority"]["value"], "Normal")
        self.assertEqual(by_name["Mark urgent"]["role"], "checkbox")
        self.assertEqual(by_name["Attach file"]["role"], "button")  # AXGroup with AXPress
        self.assertEqual(by_name["View order #4821"]["role"], "link")
        self.assertEqual(by_name["Send"]["role"], "button")

    def test_max_elements_cap(self):
        fixture = load_fixture("notes_window.json")
        elements, mapping = ax_backend.convert_ax_tree(fixture["tree"], max_elements=3)
        self.assertEqual(len(elements), 3)
        self.assertEqual(len(mapping), 3)


class TestPermissionMissing(unittest.TestCase):
    def test_untrusted_observe_and_act_return_clear_permission_needed(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=False)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)

        obs = backend.observe()
        self.assertFalse(obs["trusted"])
        self.assertEqual(obs["permission"], "accessibility_needed")
        self.assertIn("Accessibility permission needed", obs["error"])
        self.assertEqual(obs["elements"], [])
        self.assertEqual(fake.observe_calls, 0)  # Checked AXIsProcessTrusted first!

        with self.assertRaises(backends.Refused) as ctx:
            backend.act({"do": "click", "element": "e1"})
        self.assertIn("Accessibility permission needed", str(ctx.exception))
        self.assertEqual(fake.act_log, [])

    def test_session_stops_cleanly_without_model_call_when_permission_missing(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=False)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        events: list[dict] = []

        class NeverCalledPlanner:
            def take(self):
                class Fail:
                    model = "never"

                    def ask(self, *args, **kwargs):
                        raise AssertionError("Planner should not be called when AX permission is missing")

                    def kill(self):
                        pass

                return Fail()

            def close(self):
                pass

        session = Session(backend, NeverCalledPlanner(), emit=events.append)
        session.ask("save the note")
        session.thread.join(timeout=5)
        self.assertEqual(session.state, "stopped")
        refused = [e for e in events if e["event"] == "refused"]
        self.assertTrue(refused)
        self.assertIn("Accessibility permission needed", refused[0]["why"])

    def test_real_compiled_ax_helper_reports_permission_state(self):
        helper = ax_backend.AX_HELPER
        if not (os.path.isfile(helper) and os.access(helper, os.X_OK)):
            self.skipTest("ax_helper not built yet")
        out = subprocess.run([helper, "--check-permission"], capture_output=True, text=True, check=True)
        data = json.loads(out.stdout.strip())
        self.assertTrue(data["ok"])
        if data["trusted"]:
            self.skipTest("Accessibility permission is granted on this machine")
        self.assertEqual(data["error_code"], "permission_needed")
        self.assertIn("Accessibility permission needed", data["error"])

        # Also exercise the live JSON-line protocol over stdin/stdout through MacAX.
        backend = backends.MacAX(allowed=["Notes"], helper_path=helper)
        try:
            obs = backend.observe()
            self.assertFalse(obs["trusted"])
            self.assertEqual(obs["permission"], "accessibility_needed")
            self.assertIn("Accessibility permission needed", obs["error"])
            with self.assertRaises(backends.Refused) as ctx:
                backend.act({"do": "click", "element": "e1"})
            self.assertIn("Accessibility permission needed", str(ctx.exception))
        finally:
            backend.close()


class TestAllowListAndActions(unittest.TestCase):
    def test_empty_allowlist_refuses_observe_and_act(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=[], ax_client=fake)
        obs = backend.observe()
        self.assertFalse(obs.get("allowed", True))
        self.assertEqual(obs["elements"], [])
        with self.assertRaises(backends.Refused):
            backend.act({"do": "open_app", "app": "Notes"})
        with self.assertRaises(backends.Refused):
            backend.act({"do": "click", "element": "e1"})

    def test_disallowed_named_app_refused_before_helper_observe(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        obs = backend.observe(app="Mail")
        self.assertFalse(obs.get("allowed", True))
        self.assertEqual(obs["elements"], [])
        self.assertEqual(fake.observe_calls, 0)

    def test_press_set_value_focus_scroll_and_keyboard_actions(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        obs = backend.observe()
        self.assertEqual(obs["app"], "Notes")
        self.assertEqual(obs["window"], "Notes - Crew schedule")
        by_name = {e["name"]: e["id"] for e in obs["elements"]}

        # Focus search field
        res_focus = backend.act({"do": "focus", "element": by_name["Search"]})
        self.assertEqual(res_focus["action"], "focus")

        # Set value on search field
        res_set = backend.act({"do": "set_value", "element": by_name["Search"], "value": "crew"})
        self.assertEqual(res_set["action"], "set_value")

        # Scroll notes list
        res_scroll = backend.act({"do": "scroll", "element": by_name["Notes list"], "direction": "down", "amount": 4})
        self.assertEqual(res_scroll["action"], "scroll")

        # Keyboard input
        res_key = backend.act({"do": "press", "keys": "cmd+f"})
        self.assertEqual(res_key["action"], "key")

        # Type into note body
        res_type = backend.act({"do": "type", "element": by_name["Note body"], "text": " at 7am"})
        self.assertEqual(res_type["action"], "type")

        # Press Save note (explicit press on element)
        res_press = backend.act({"do": "press", "element": by_name["Save note"]})
        self.assertEqual(res_press["action"], "press")

        # Disabled button is refused
        with self.assertRaises(backends.Refused):
            backend.act({"do": "click", "element": by_name["Share"]})

        # Re-observing after Reach's own edits must NOT falsely mark them human-edited
        obs2 = backend.observe()
        self.assertEqual(obs2["human_edited_fields"], [])
        self.assertEqual(obs2["window"], "Notes - Saved")

        self.assertEqual(
            [a["action"] for a in fake.act_log],
            ["focus", "set_value", "scroll", "key", "type", "press"],
        )


class TestTakeoverAndGenerationLock(unittest.TestCase):
    def test_focus_change_takeover_refuses_effect_and_suspends(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        takeovers: list[str] = []
        backend = backends.MacAX(allowed=["Notes"], on_human=takeovers.append, ax_client=fake)
        obs = backend.observe()
        save_id = next(e["id"] for e in obs["elements"] if e["name"] == "Save note")

        # Person clicks into Search field (node_id=6) after observation.
        fake.human_focus(6)

        with self.assertRaises(backends.Refused) as ctx:
            backend.act({"do": "click", "element": save_id})
        self.assertIn("person used this window", str(ctx.exception).lower())
        self.assertEqual(len(takeovers), 1)
        self.assertIn("focus moved", takeovers[0])
        self.assertEqual(fake.act_log, [])

    def test_value_change_takeover_refuses_and_blocks_late_speech_overwrite(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        holder: dict = {}
        backend = backends.MacAX(
            allowed=["Notes"],
            on_human=lambda d: holder["s"].human_input(d),
            ax_client=fake,
        )
        events: list[dict] = []

        # Turn 1 plan tries to overwrite Note body, then press Save note.
        obs0 = backend.observe()
        note_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Note body")
        save_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Save note")

        plan1 = json.dumps({
            "target": {"computer": "this Mac", "app": "Notes", "window": "Notes - Crew schedule"},
            "say": "Updating the note.",
            "actions": [
                {"do": "set_value", "element": note_id, "value": "Reach text"},
                {"do": "click", "element": save_id},
            ],
            "expect": {"title_contains": "Saved"},
            "status": "done",
        })
        # Simulate the person typing into Note body (node_id=11) right before Reach acts.
        triggered = {"done": False}

        def inject_human(*_args):
            if not triggered["done"]:
                triggered["done"] = True
                fake.human_type(11, "Owner typed this")

        fake.on_before_act = inject_human
        session = holder["s"] = Session(backend, Replay([plan1]), emit=events.append, streaming=False)
        session.ask("write Reach text in the note")
        session.thread.join(timeout=5)

        self.assertEqual(session.state, "suspended")
        self.assertEqual(fake.act_log, [])  # Neither set_value nor click ran!
        # Verify the person's text is intact in the AX layer.
        self.assertEqual(fake._index_nodes(fake.fixture["tree"])[11]["value"], "Owner typed this")

        # Now late speech arrives in a fresh request: Reach must STILL refuse overwriting the field.
        fake.on_before_act = None
        late_plan = json.dumps({
            "target": {"computer": "this Mac", "app": "Notes", "window": "Notes - Crew schedule"},
            "say": "Writing note again.",
            "actions": [{"do": "set_value", "element": note_id, "value": "Late speech text"}],
            "expect": {"text_contains": "Late speech text"},
            "status": "done",
        })
        session.planner = Replay([late_plan])
        session.ask("write Late speech text")
        session.thread.join(timeout=5)

        self.assertEqual(fake.act_log, [])
        self.assertEqual(fake._index_nodes(fake.fixture["tree"])[11]["value"], "Owner typed this")
        self.assertTrue(any("person edited this field" in e.get("why", "").lower() for e in events if e["event"] == "refused"))

    def test_app_switch_takeover_refuses_effect(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        obs = backend.observe()
        save_id = next(e["id"] for e in obs["elements"] if e["name"] == "Save note")

        fake.human_switch_app("Safari")
        with self.assertRaises(backends.Refused) as ctx:
            backend.act({"do": "click", "element": save_id})
        self.assertIn("Safari", str(ctx.exception))
        self.assertEqual(fake.act_log, [])

    def test_generation_lock_blocks_effects_after_stop(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        obs0 = backend.observe()
        note_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Note body")
        save_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Save note")

        # Planner blocks until we call session.stop() and then tries to deliver a late reply.
        release = threading.Event()
        started = threading.Event()

        class SlowPlanner:
            def take(self):
                class Slow:
                    model = "slow"

                    def ask(self, content, on_text=None):
                        started.set()
                        release.wait(timeout=5)
                        return json.dumps({
                            "target": {"app": "Notes"},
                            "say": "Acting late.",
                            "actions": [
                                {"do": "type", "element": note_id, "text": "late"},
                                {"do": "click", "element": save_id},
                            ],
                            "expect": {"title_contains": "Saved"},
                            "status": "done",
                        }), 0.1

                    def kill(self):
                        release.set()

                return Slow()

            def close(self):
                pass

        events: list[dict] = []
        session = Session(backend, SlowPlanner(), emit=events.append, streaming=False)
        session.ask("update and save note")
        self.assertTrue(started.wait(timeout=5))
        session.stop()
        session.thread.join(timeout=5)

        self.assertEqual(session.state, "stopped")
        self.assertEqual(fake.act_log, [])
        self.assertEqual([e for e in events if e["event"] == "effect"], [])

    def test_stop_between_two_actions_under_generation_lock(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        obs0 = backend.observe()
        note_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Note body")
        save_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Save note")

        plan = json.dumps({
            "target": {"app": "Notes"},
            "say": "Typing and saving.",
            "actions": [
                {"do": "type", "element": note_id, "text": " added"},
                {"do": "click", "element": save_id},
            ],
            "expect": {"title_contains": "Saved"},
            "status": "done",
        })
        events: list[dict] = []
        session = Session(backend, Replay([plan]), emit=events.append, streaming=False)

        def on_event(ev):
            events.append(ev)
            if ev["event"] == "effect":
                session.stop()

        session.emit_fn = on_event
        session.ask("add text and save")
        session.thread.join(timeout=5)

        self.assertEqual(session.state, "stopped")
        # Only the first action ran; the second action was blocked by the generation lock.
        self.assertEqual(len(fake.act_log), 1)
        self.assertEqual(fake.act_log[0]["action"], "type")

    def test_sensitive_controls_require_approval_and_silence_declines(self):
        fake = FakeAXClient(load_fixture("compose_and_login_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Google Chrome"], ax_client=fake)
        obs0 = backend.observe()
        send_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Send")

        # 1. Explicit AX press on Send without approval -> declined on silence.
        plan_send = json.dumps({
            "target": {"app": "Google Chrome"},
            "say": "Sending message.",
            "actions": [{"do": "press", "element": send_id}],
            "expect": {"text_contains": "Sent"},
            "status": "done",
        })
        events: list[dict] = []
        session = Session(backend, Replay([plan_send]), emit=events.append, approval_timeout=0.15, streaming=False)
        session.ask("send the message")
        session.thread.join(timeout=5)

        self.assertEqual(session.state, "stopped")
        self.assertEqual(fake.act_log, [])
        self.assertTrue(any(e["event"] == "declined" for e in events))

        # 2. Return key while a text field is focused -> waits for approval, silence declines.
        plan_return = json.dumps({
            "target": {"app": "Google Chrome"},
            "say": "Pressing Return.",
            "actions": [{"do": "press", "keys": "return"}],
            "expect": {"text_contains": "Sent"},
            "status": "done",
        })
        events2: list[dict] = []
        session2 = Session(backend, Replay([plan_return]), emit=events2.append, approval_timeout=0.15, streaming=False)
        session2.ask("submit with return")
        session2.thread.join(timeout=5)

        self.assertEqual(session2.state, "stopped")
        self.assertEqual(fake.act_log, [])
        self.assertTrue(any(e["event"] == "declined" for e in events2))

    def test_verified_end_to_end_session_with_fake_ax(self):
        fake = FakeAXClient(load_fixture("notes_window.json"), trusted=True)
        backend = backends.MacAX(allowed=["Notes"], ax_client=fake)
        obs0 = backend.observe()
        note_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Note body")
        save_id = next(e["id"] for e in obs0["elements"] if e["name"] == "Save note")

        plan = json.dumps({
            "target": {"computer": "this Mac", "app": "Notes", "window": "Notes - Crew schedule"},
            "say": "Updating note and saving.",
            "actions": [
                {"do": "set_value", "element": note_id, "value": "Delivery moved to Friday"},
                {"do": "click", "element": save_id},
            ],
            "expect": {"title_contains": "Saved", "text_contains": "Delivery moved to Friday"},
            "status": "done",
        })
        events: list[dict] = []
        session = Session(backend, Replay([plan]), emit=events.append, streaming=False)
        session.ask("change delivery to Friday and save")
        session.thread.join(timeout=5)

        self.assertEqual(session.state, "done")
        results = [e for e in events if e["event"] == "result"]
        self.assertTrue(results and results[-1]["verified"] is True)
        self.assertEqual([a["action"] for a in fake.act_log], ["set_value", "press"])

    def test_backend_registered_in_backends_and_factory(self):
        self.assertIs(backends.BACKENDS["ax"], backends.MacAX)
        self.assertIs(backends.BACKENDS["mac"], backends.Mac)
        self.assertIs(backends.BACKENDS["sim"], backends.SimMac)
        self.assertIs(backends.BACKENDS["testbed"], backends.Testbed)

    def test_operator_loop_serve_factory_selects_ax_backend(self):
        helper = ax_backend.AX_HELPER
        if not (os.path.isfile(helper) and os.access(helper, os.X_OK)):
            self.skipTest("ax_helper not built yet")
        # Verify operator_loop.py serve --backend ax constructs MacAX without touching any app.
        import operator_loop
        import planner as planner_mod

        orig_planner = operator_loop.Planner
        created = []

        class StubPlanner:
            def __init__(self, model="sonnet"):
                self.model = model

            def take(self):
                class One:
                    model = "stub"

                    def ask(self, *args, **kwargs):
                        return None, 0.0

                    def kill(self):
                        pass

                return One()

            def close(self):
                pass

        orig_stdin, orig_stdout = sys.stdin, sys.stdout
        import io
        buf_in = io.StringIO(json.dumps({"type": "request", "text": "check status"}) + "\n")
        buf_out = io.StringIO()
        try:
            operator_loop.Planner = StubPlanner
            sys.stdin, sys.stdout = buf_in, buf_out
            operator_loop.serve("ax", "sonnet")
        finally:
            operator_loop.Planner = orig_planner
            sys.stdin, sys.stdout = orig_stdin, orig_stdout
        lines = [json.loads(l) for l in buf_out.getvalue().splitlines() if l.strip()]
        self.assertTrue(lines and lines[0]["event"] == "ready")
        self.assertEqual(lines[0]["backend"], "this Mac (Accessibility)")


if __name__ == "__main__":
    unittest.main()
