"""Real Mac Accessibility backend (MacAX) and AX-to-element conversion.

Observes the frontmost or named allowed app's window via the macOS Accessibility
API (through the bundled Swift `ax_helper` executable) and converts the AX tree
into the element list that Reach's general operator planner consumes.

Safety properties preserved:
- Checks AXIsProcessTrusted first and returns a clear "Accessibility permission needed"
  result instead of failing silently.
- Refuses every app not on the explicit allow list (REACH_ALLOW_APPS, empty by default).
- Detects human takeover (focus move, app/window switch, or field value change since
  the last observation), triggers `on_human`, and refuses the effect.
- Remembers human-edited fields across re-observations so late speech never overwrites them.
- Never exposes AXSecureTextField (password) values.
"""

from __future__ import annotations

import json
import os
import re
import socket
import subprocess
import threading

HERE = os.path.dirname(os.path.abspath(__file__))

AX_HELPER = next(
    (
        p
        for p in (
            os.path.join(HERE, "ax_helper"),
            os.path.join(HERE, "..", "build", "general", "ax_helper"),
            os.path.join(HERE, "..", "build", "91503", "Reach.app", "Contents", "Resources", "General", "ax_helper"),
        )
        if os.path.isfile(p) and os.access(p, os.X_OK)
    ),
    os.path.join(HERE, "ax_helper"),
)

PERMISSION_NEEDED_MSG = (
    "Accessibility permission needed. Grant Accessibility access in "
    "System Settings > Privacy & Security > Accessibility."
)

# Maps macOS AXRole values to the normalized role vocabulary the planner &
# operator_loop expect (notably "field" for text inputs so sensitive-Return
# and human-edit guards apply automatically).
AX_ROLE_MAP: dict[str, str] = {
    "AXButton": "button",
    "AXDisclosureTriangle": "button",
    "AXIncrementor": "button",
    "AXPopUpButton": "menu",
    "AXMenuButton": "menu",
    "AXMenu": "menu",
    "AXMenuItem": "menu",
    "AXMenuBarItem": "menu",
    "AXLink": "link",
    "AXTextField": "field",
    "AXTextArea": "field",
    "AXComboBox": "field",
    "AXSearchField": "field",
    "AXCheckBox": "checkbox",
    "AXRadioButton": "radio",
    "AXTab": "tab",
    "AXStaticText": "text",
    "AXHeading": "text",
    "AXSlider": "slider",
    "AXScrollArea": "scroll",
    "AXList": "list",
    "AXOutline": "list",
    "AXTable": "list",
    "AXRow": "row",
    "AXCell": "row",
    "AXImage": "image",
}

CONTAINER_ROLES = {
    "AXWindow",
    "AXSheet",
    "AXDrawer",
    "AXGroup",
    "AXSplitGroup",
    "AXSplitter",
    "AXToolbar",
    "AXTabGroup",
    "AXWebArea",
    "AXLayoutArea",
    "AXLayoutItem",
    "AXScrollBar",
    "AXGenericElement",
    "AXUnknown",
}

INTERACTIVE_ROLES = {"button", "menu", "link", "field", "checkbox", "radio", "tab", "slider"}
VALUE_BEARING_ROLES = {"field", "checkbox", "radio", "slider", "menu"}


def _clean_text(raw, limit: int = 160) -> str:
    if raw is None:
        return ""
    text = re.sub(r"\s+", " ", str(raw)).strip()
    return text[:limit]


def _normalize_frame(frame: dict | None) -> dict | None:
    if not isinstance(frame, dict):
        return None
    try:
        x = round(float(frame.get("x", 0)))
        y = round(float(frame.get("y", 0)))
        w = round(float(frame.get("w", 0)))
        h = round(float(frame.get("h", 0)))
    except (TypeError, ValueError):
        return None
    return {"x": x, "y": y, "w": w, "h": h}


def _normalize_role(node: dict) -> str:
    ax_role = str(node.get("ax_role") or "AXUnknown")
    subrole = str(node.get("ax_subrole") or "")
    if subrole == "AXTabButton":
        return "tab"
    if subrole in ("AXSearchField", "AXSecureTextField"):
        return "field"
    if ax_role in AX_ROLE_MAP:
        return AX_ROLE_MAP[ax_role]
    actions = set(node.get("actions") or [])
    if ax_role in CONTAINER_ROLES and "AXPress" in actions:
        return "button"
    if ax_role.startswith("AX") and len(ax_role) > 2:
        return ax_role[2:].lower()
    return ax_role.lower() or "unknown"


def _resolve_name(node: dict, role: str, is_secure: bool) -> str:
    for key in ("title", "description", "placeholder", "title_ui_text", "help"):
        text = _clean_text(node.get(key))
        if text:
            return text
    if role == "text" and not is_secure:
        text = _clean_text(node.get("value"))
        if text:
            return text
    return ""


def convert_ax_tree(
    tree: dict | None,
    max_elements: int = 200,
) -> tuple[list[dict], dict[str, int]]:
    """Convert a raw AX node tree into the planner's flat element list.

    Returns (elements, element_to_node) where each element has:
      id, role, name, enabled, frame, x, y, and optionally value, focused, secure.
    IDs ("e1", "e2", ...) are deterministic and stable within one observation.
    """
    if not isinstance(tree, dict):
        return [], {}

    elements: list[dict] = []
    element_to_node: dict[str, int] = {}

    def walk(node: dict, parent_label: str | None = None, parent_role: str | None = None):
        if len(elements) >= max_elements or not isinstance(node, dict):
            return
        if node.get("hidden") is True:
            return

        ax_role = str(node.get("ax_role") or "AXUnknown")
        subrole = str(node.get("ax_subrole") or "")
        is_secure = bool(node.get("secure")) or subrole == "AXSecureTextField"
        role = _normalize_role(node)
        name = _resolve_name(node, role, is_secure)
        frame = _normalize_frame(node.get("frame"))
        focused = bool(node.get("focused"))
        enabled = bool(node.get("enabled", True))
        actions = list(node.get("actions") or [])
        has_valid_frame = frame is not None and frame["w"] >= 1 and frame["h"] >= 1

        # Decide whether to emit this node as a planner element.
        emit = False
        if ax_role in CONTAINER_ROLES and role not in INTERACTIVE_ROLES:
            if focused:
                emit = True
        elif role == "scroll":
            emit = has_valid_frame and bool(node.get("children"))
        elif role in INTERACTIVE_ROLES:
            emit = has_valid_frame or focused or bool(name) or node.get("value") is not None
        elif role == "text":
            # Skip static text that merely repeats its interactive parent's label.
            duplicate_parent = (
                not focused
                and parent_role in INTERACTIVE_ROLES
                and parent_label
                and name
                and name.lower() == parent_label.lower()
            )
            emit = bool(name) and not duplicate_parent and (has_valid_frame or frame is None)
        elif role in ("row", "list"):
            emit = bool(name) and (has_valid_frame or focused)
        elif role == "image":
            emit = bool(name) and (has_valid_frame or focused)
        else:
            emit = (bool(name) or focused) and (has_valid_frame or focused)

        # Drop zero-sized off-layout elements unless focused.
        if emit and frame is not None and not has_valid_frame and not focused:
            emit = False

        next_parent_label = parent_label
        next_parent_role = parent_role

        if emit:
            eid = f"e{len(elements) + 1}"
            item: dict = {
                "id": eid,
                "role": role,
                "name": name,
                "enabled": enabled,
            }
            if is_secure:
                item["secure"] = True
            else:
                raw_val = node.get("value")
                if raw_val is not None:
                    val = raw_val if isinstance(raw_val, (bool, int, float)) else _clean_text(raw_val, limit=500)
                    if role in VALUE_BEARING_ROLES or (isinstance(val, str) and val and val != name):
                        item["value"] = val
                elif role == "field":
                    item["value"] = ""
            if frame is not None:
                item["frame"] = frame
                item["x"] = round(frame["x"] + frame["w"] / 2)
                item["y"] = round(frame["y"] + frame["h"] / 2)
            if focused:
                item["focused"] = True
            if ax_role != "AXUnknown":
                item["ax_role"] = ax_role
            if actions and role in ("scroll",):
                item["actions"] = actions
            elements.append(item)
            if "node_id" in node:
                element_to_node[eid] = int(node["node_id"])
            if role in INTERACTIVE_ROLES and name:
                next_parent_label = name
                next_parent_role = role

        for child in node.get("children") or []:
            if len(elements) >= max_elements:
                break
            walk(child, next_parent_label, next_parent_role)

    walk(tree)
    return elements, element_to_node


class SwiftAXClient:
    """Persistent JSON-line client for the Swift `ax_helper` executable."""

    def __init__(self, helper_path: str | None = None, timeout: float = 10.0):
        self.helper_path = helper_path or AX_HELPER
        self.helper_path_explicit = helper_path is not None
        self._sock: socket.socket | None = None
        self._sock_dead = False
        self._rf = self._wf = None
        self.timeout = timeout
        self._lock = threading.Lock()
        self._proc: subprocess.Popen | None = None
        self._n = 0

    def _connect_broker(self) -> bool:
        """Use the helper that Reach.app launched, so macOS attributes
        Accessibility to Reach.app and not to Python. The bytes are the same
        JSON lines the helper speaks on stdin and stdout."""
        path = os.environ.get("REACH_AX_SOCKET")
        if not path or self.helper_path_explicit:
            return False
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(self.timeout)
        try:
            sock.connect(path)
        except OSError:
            sock.close()
            return False
        self._sock = sock
        self._rf = sock.makefile("r", encoding="utf-8", newline="\n")
        self._wf = sock.makefile("w", encoding="utf-8", newline="\n")
        return True

    def _alive(self) -> bool:
        if self._sock is not None:
            return not self._sock_dead
        return self._proc is not None and self._proc.poll() is None

    def _ensure_started(self):
        if self._alive():
            return
        self._sock = None
        self._sock_dead = False
        if self._connect_broker():
            self._read_greeting(self._rf)
            return
        if not (os.path.isfile(self.helper_path) and os.access(self.helper_path, os.X_OK)):
            raise RuntimeError(f"AX helper binary not found at {self.helper_path}. Run Mac/Reach/build.sh.")
        self._proc = subprocess.Popen(
            [self.helper_path],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )
        self._rf, self._wf = self._proc.stdout, self._proc.stdin
        self._read_greeting(self._rf)

    @staticmethod
    def _read_greeting(rf):
        ready_line = rf.readline()
        if not ready_line:
            raise RuntimeError("AX helper exited before sending ready event.")
        packet = json.loads(ready_line)
        if packet.get("event") != "ready":
            raise RuntimeError(f"Unexpected AX helper greeting: {packet}")

    def _call(self, **cmd) -> dict:
        with self._lock:
            self._ensure_started()
            self._n += 1
            cmd["id"] = self._n
            try:
                self._wf.write(json.dumps(cmd) + "\n")
                self._wf.flush()
                line = self._rf.readline()
            except (OSError, ValueError):
                self._sock_dead = True
                return {"ok": False, "error": "AX helper closed unexpectedly."}
            if not line:
                self._sock_dead = True
                return {"ok": False, "error": "AX helper closed unexpectedly."}
            try:
                return json.loads(line)
            except ValueError:
                return {"ok": False, "error": "Invalid JSON from AX helper."}

    def is_trusted(self) -> bool:
        reply = self._call(cmd="check_permission")
        return bool(reply.get("trusted"))

    def observe(self, app: str | None = None, allowed_apps: list[str] | None = None) -> dict:
        cmd: dict = {"cmd": "observe"}
        if app:
            cmd["app"] = app
        if allowed_apps is not None:
            cmd["allowed_apps"] = list(allowed_apps)
        return self._call(**cmd)

    def act(
        self,
        obs_id: int,
        node_id: int | None,
        action: str,
        params: dict | None = None,
        expected_app: str | None = None,
    ) -> dict:
        cmd: dict = {"cmd": "act", "obs_id": obs_id, "action": action, "check_takeover": True}
        if node_id is not None:
            cmd["node_id"] = node_id
        if expected_app:
            cmd["expected_app"] = expected_app
        if params:
            cmd.update(params)
        return self._call(**cmd)

    def close(self):
        with self._lock:
            if self._sock is not None:
                for f in (self._wf, self._rf):
                    try:
                        f.close()
                    except (OSError, ValueError):
                        pass
                try:
                    self._sock.close()
                except OSError:
                    pass
                self._sock = None
                return
            if self._proc is None:
                return
            try:
                if self._proc.poll() is None and self._proc.stdin:
                    self._proc.stdin.write(json.dumps({"id": 0, "cmd": "quit"}) + "\n")
                    self._proc.stdin.flush()
            except (BrokenPipeError, OSError):
                pass
            try:
                self._proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self._proc.kill()
                self._proc.wait(timeout=2)
            for stream in (self._proc.stdin, self._proc.stdout):
                if stream is not None:
                    try:
                        stream.close()
                    except OSError:
                        pass
            self._proc = None


def _field_key(element: dict) -> str:
    role = element.get("role") or "field"
    name = (element.get("name") or "").strip().lower()
    if name:
        return f"{role}:{name}"
    return f"{role}:{element.get('id', '')}"


class MacAX:
    """Real Mac backend powered by the macOS Accessibility API.

    Conforms to Reach's Backend protocol (name, observe(), act(action), close()).
    """

    name = "this Mac (Accessibility)"

    def __init__(
        self,
        allowed: set[str] | list[str] | None = None,
        app: str | None = None,
        on_human=None,
        ax_client=None,
        helper_path: str | None = None,
    ):
        if allowed is None:
            raw = os.environ.get("REACH_ALLOW_APPS", "")
            self.allowed = {a.strip() for a in raw.split(",") if a.strip()}
        else:
            self.allowed = {a.strip() for a in allowed if str(a).strip()}
        self._allowed_lower = {a.lower() for a in self.allowed}
        self.target_app = app or os.environ.get("REACH_AX_APP") or None
        self.on_human = on_human
        self.ax = ax_client if ax_client is not None else SwiftAXClient(helper_path=helper_path)
        self._lock = threading.RLock()
        self._obs_id: int | None = None
        self._obs_app: str | None = None
        self._obs_window: str | None = None
        self._elements: dict[str, dict] = {}
        self._element_to_node: dict[str, int] = {}
        self._node_to_element: dict[int, str] = {}
        self._human_edited_keys: set[tuple[str, str, str]] = set()
        self._last_field_values: dict[tuple[str, str, str], str] = {}

    def _is_allowed(self, app_name: str | None) -> bool:
        return bool(app_name) and app_name.lower() in self._allowed_lower

    def _permission_observation(self, requested_app: str | None = None) -> dict:
        return {
            "computer": "this Mac",
            "app": requested_app,
            "front_app": None,
            "window": None,
            "elements": [],
            "trusted": False,
            "permission": "accessibility_needed",
            "error": "Accessibility permission needed",
            "note": PERMISSION_NEEDED_MSG,
        }

    def observe(self, app: str | None = None) -> dict:
        with self._lock:
            requested = app or self.target_app
            if not self.ax.is_trusted():
                return self._permission_observation(requested)
            if requested and not self._is_allowed(requested):
                return {
                    "computer": "this Mac",
                    "app": requested,
                    "front_app": requested,
                    "window": None,
                    "elements": [],
                    "trusted": True,
                    "allowed": False,
                    "note": f"{requested} is not on the owner's allow list (REACH_ALLOW_APPS).",
                }

            raw = self.ax.observe(app=requested, allowed_apps=sorted(self.allowed))
            if raw.get("error_code") == "permission_needed" or raw.get("trusted") is False:
                return self._permission_observation(requested)
            if raw.get("error_code") == "app_not_allowed":
                observed_app = raw.get("app") or requested
                return {
                    "computer": "this Mac",
                    "app": observed_app,
                    "front_app": observed_app,
                    "window": None,
                    "elements": [],
                    "trusted": True,
                    "allowed": False,
                    "note": f"{observed_app} is not on the owner's allow list (REACH_ALLOW_APPS).",
                }
            if not raw.get("ok"):
                return {
                    "computer": "this Mac",
                    "app": raw.get("app") or requested,
                    "front_app": raw.get("app") or requested,
                    "window": None,
                    "elements": [],
                    "trusted": True,
                    "note": raw.get("error") or "Could not observe target window.",
                }

            observed_app = raw.get("app") or requested
            if not self._is_allowed(observed_app):
                return {
                    "computer": "this Mac",
                    "app": observed_app,
                    "front_app": observed_app,
                    "window": None,
                    "elements": [],
                    "trusted": True,
                    "allowed": False,
                    "note": f"{observed_app} is not on the owner's allow list (REACH_ALLOW_APPS).",
                }

            observed_window = raw.get("window") or ""
            elements, element_to_node = convert_ax_tree(raw.get("tree"))

            # Track unexpected field value changes across re-observations of the same window
            # so manual edits are preserved and marked "human" on the element.
            human_edited_names: list[str] = []
            for el in elements:
                if el.get("role") != "field" or el.get("secure"):
                    continue
                fkey = (observed_app.lower(), observed_window, _field_key(el))
                cur_val = str(el.get("value", ""))
                if fkey in self._last_field_values and self._last_field_values[fkey] != cur_val:
                    self._human_edited_keys.add(fkey)
                self._last_field_values[fkey] = cur_val
                if fkey in self._human_edited_keys:
                    el["human"] = True
                    human_edited_names.append(el.get("name") or el["id"])

            self._obs_id = raw.get("obs_id")
            self._obs_app = observed_app
            self._obs_window = observed_window
            self._elements = {e["id"]: e for e in elements}
            self._element_to_node = element_to_node
            self._node_to_element = {nid: eid for eid, nid in element_to_node.items()}

            obs = {
                "computer": "this Mac",
                "app": observed_app,
                "front_app": observed_app,
                "window": observed_window or None,
                "url": raw.get("url"),
                "trusted": True,
                "human_edited_fields": sorted(set(human_edited_names)),
                "elements": elements,
            }
            if raw.get("note"):
                obs["note"] = raw["note"]
            return obs

    def _record_takeover(self, detail: str, changed_nodes: list[int]):
        if self._obs_app is not None:
            win = self._obs_window or ""
            for nid in changed_nodes:
                eid = self._node_to_element.get(int(nid))
                el = self._elements.get(eid) if eid else None
                if el is not None:
                    self._human_edited_keys.add((self._obs_app.lower(), win, _field_key(el)))
        if self.on_human:
            self.on_human(detail)

    def _focused_element(self) -> dict | None:
        for el in self._elements.values():
            if el.get("focused"):
                return el
        return None

    def act(self, action: dict) -> dict:
        from backends import Refused

        with self._lock:
            if not self.ax.is_trusted():
                raise Refused(PERMISSION_NEEDED_MSG)

            kind = str(action.get("do") or "").lower()

            if kind in ("open_app", "open_url"):
                app = action.get("app") or self.target_app
                if not self._is_allowed(app):
                    raise Refused(f"{app} is not on the owner's allow list for real runs.")
                if kind == "open_url":
                    url = str(action.get("url", ""))
                    if not url.startswith(("https://", "http://")):
                        raise Refused("Only web URLs.")
                    cmd = ["open", "-a", app, url]
                else:
                    cmd = ["open", "-a", app]
                subprocess.run(cmd, check=True)
                return {"command": cmd}

            if self._obs_id is None or not self._obs_app:
                raise Refused("Observe an allowed window before acting.")
            if not self._is_allowed(self._obs_app):
                raise Refused(f"{self._obs_app} is not on the owner's allow list for real runs.")

            eid = action.get("element")
            element = self._elements.get(eid) if eid else None
            node_id = self._element_to_node.get(eid) if eid else None

            if eid and (element is None or node_id is None):
                raise Refused(f"No element {eid} in the last observation.")

            params: dict = {}
            if kind == "click":
                if element is None:
                    raise Refused("click requires an element id from the last observation.")
                ax_action = "press"
            elif kind == "press":
                if action.get("keys"):
                    ax_action = "key"
                    params["keys"] = str(action["keys"])
                else:
                    if element is None:
                        raise Refused("press requires an element id or keys.")
                    ax_action = "press"
            elif kind == "key":
                keys = str(action.get("keys") or "")
                if not keys:
                    raise Refused("key requires a keys specification.")
                ax_action = "key"
                params["keys"] = keys
            elif kind == "set_value":
                if element is None:
                    raise Refused("set_value requires an element id from the last observation.")
                ax_action = "set_value"
                params["value"] = action["value"] if "value" in action else str(action.get("text", ""))
            elif kind == "type":
                ax_action = "type"
                params["text"] = str(action.get("text", action.get("value", "")))
            elif kind == "focus":
                if element is None:
                    raise Refused("focus requires an element id from the last observation.")
                ax_action = "focus"
            elif kind == "scroll":
                if element is None:
                    raise Refused("scroll requires an element id from the last observation.")
                ax_action = "scroll"
                params["direction"] = str(action.get("direction", "down"))
                params["amount"] = int(action.get("amount", 3))
            else:
                raise Refused(f"Unknown action {kind}")

            if element is not None and ax_action in ("press", "set_value", "type") and not element.get("enabled", True):
                raise Refused(f"Element {eid} ({element.get('name') or element.get('role')}) is disabled.")

            # Protect human-edited fields even if act() is called directly.
            if ax_action in ("set_value", "type"):
                target_field = element or self._focused_element()
                if target_field is not None:
                    fkey = (self._obs_app.lower(), self._obs_window or "", _field_key(target_field))
                    if fkey in self._human_edited_keys:
                        raise Refused("The person edited this field. Reach will not overwrite it.")

            reply = self.ax.act(
                obs_id=self._obs_id,
                node_id=node_id,
                action=ax_action,
                params=params,
                expected_app=self._obs_app,
            )

            if reply.get("error_code") == "permission_needed" or reply.get("trusted") is False:
                raise Refused(PERMISSION_NEEDED_MSG)

            if reply.get("takeover"):
                detail = str(reply.get("detail") or "manual input")
                changed = list(reply.get("changed_nodes") or [])
                self._record_takeover(detail, changed)
                raise Refused(f"The person used this window ({detail}). Reach did not act.")

            if not reply.get("ok"):
                raise Refused(str(reply.get("error") or f"AX {ax_action} failed."))

            # Keep our field-value baseline in sync with Reach's own edits.
            if ax_action in ("set_value", "type"):
                target_field = element or self._focused_element()
                if target_field is not None and target_field.get("role") == "field" and not target_field.get("secure"):
                    fkey = (self._obs_app.lower(), self._obs_window or "", _field_key(target_field))
                    if "new_value" in reply:
                        self._last_field_values[fkey] = str(reply["new_value"])
                    elif ax_action == "set_value":
                        self._last_field_values[fkey] = str(params["value"])
                    else:
                        self._last_field_values[fkey] = self._last_field_values.get(fkey, "") + str(params["text"])

            return {k: v for k, v in reply.items() if k not in ("reply", "ok")}

    def close(self):
        self.ax.close()
