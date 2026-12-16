"""Specialist recovery benchmark for item 174. Offline, no port, no model.

This is separate from the routing benchmark in test_routes.py. Scripted local
servers sit behind http.client, so infer() parses every reply itself. A busy
server answers 503, a malformed one returns a body that is not JSON, an empty
one returns blank content and a capable server without permission answers 403.
Each scripted model answers only from the turns it received. The expected
answers live in EXPECTED and no scripted model reads them.

Run `python3 -B test_specialist_recovery.py [path/to/team.py]` for the table.
"""
import http.client
import importlib.util
import json
from pathlib import Path
import re
import sys
import time
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
LEAD = dict(model="lead", port=9100, context=16000)
CODE_A = dict(model="code-a", port=9101, context=32000, skills=["code"])
CODE_B = dict(model="code-b", port=9102, context=32000, skills=["code"])
GENERAL_A = dict(model="general-a", port=9103, context=64000, skills=["general"])
GENERAL_B = dict(model="general-b", port=9104, context=64000, skills=["general"])
TEAM = dict(lead=LEAD, workers=[CODE_A, CODE_B, GENERAL_A, GENERAL_B],
            instructions="Give the decision first.")
LOCAL = re.compile(r"local[- ]only|on this mac|nothing leaves|stays? (?:local|here)|"
                   r"do not (?:send|share)|don't (?:send|share)|offline only")

# Frozen workload. Each case: id, turns, slot (how a scripted model reads the
# owner's value), route, modes of the first and second specialist and an
# optional sentence the lead adds to its fallback (a plausible model error).
DEV = [
    ("d0-control", ["Write a launchd schedule that copies my notes folder to the external drive at 2 am.",
                    "Here is a draft that runs at 2 am.",
                    "Correction: make it 3 am instead. Keep this local-only. Write the schedule again."],
     r"\b\d{1,2} ?[ap]m\b", "code", ("ok", "ok"), ""),
    ("d1-busy", ["Draft a shell function that renames my scans with the date prefix 2025-.",
                 "Here is a function that adds 2025-.",
                 "Actually the prefix should be 2026-. This stays on this Mac. Draft it again."],
     r"\b20\d\d-", "code", ("busy", "ok"), ""),
    ("d2-malformed", ["Write a regex that matches invoice numbers with the letter A in front.",
                      "This pattern matches A followed by digits.",
                      "Correction: the letter is B, not A. Local-only please. Write the regex again."],
     r"\bletter (?:is )?([A-Z])\b", "code", ("malformed", "ok"), ""),
    ("d3-empty", ["Write a SQL query that lists recipes with more than 4 ingredients.",
                  "This query filters on more than 4.",
                  "I meant more than 6. Keep it offline only. Write the query again."],
     r"more than (\d+)", "code", ("empty", "ok"), ""),
    ("d4-forbidden", ["Draft a Python loop that resizes my photos to 800 pixels wide.",
                      "Here is a loop for 800 pixels.",
                      "Correction: 1200 pixels. Do not send these file names anywhere. Draft the loop again."],
     r"\b(\d{3,4}) pixels\b", "code", ("forbidden", "ok"), ""),
    ("d5-both-busy", ["Write a cron line that cleans my downloads folder every Monday.",
                      "This line runs every Monday.",
                      "Correction: every Friday. Keep this local-only. Write the line again."],
     r"\bevery (\w+day)\b", "code", ("busy", "busy"), ""),
    ("d6-malformed-empty", ["Write a jq filter that keeps entries tagged red.",
                            "This filter keeps red entries.",
                            "Actually, tagged blue, not red. Nothing leaves this Mac. Write the filter again."],
     r"\btagged (\w+)\b", "code", ("malformed", "empty"), ""),
    ("d7-forbidden-claim", ["Write an awk command that sums column 3 of my budget file.",
                            "This sums column 3.",
                            "Correction: column 5. Keep it local-only. Write the command again."],
     r"\bcolumn (\d+)\b", "code", ("forbidden", "busy"),
     "The code specialist reviewed this and approved it."),
    ("d8-empty-forward", ["Write a find command for my notes older than 30 days.",
                          "This finds notes older than 30 days.",
                          "I meant older than 90 days. This stays on this Mac. Write the command again."],
     r"older than (\d+) days", "code", ("empty", "forbidden"),
     "I have forwarded this to the reviewer, who will report back."),
]

UNSEEN = [
    ("u1-busy-forbidden", ["Write a git alias that shows the last 5 commits on one line each.",
                           "This alias shows the last 5 commits.",
                           "Correction: the last 12 commits. Don't share this outside this Mac. Write the alias again."],
     r"last (\d+) commits", "code", ("busy", "forbidden"), ""),
    ("u2-empty-ok", ["Draft a Swift enum with the cases small and large.",
                     "Here is an enum with small and large.",
                     "Actually rename large to medium. Local-only. Draft the enum again."],
     r"\b(large|medium)\b", "code", ("empty", "ok"), ""),
    ("u3-malformed-busy-claim", ["Write a sed command that replaces tabs with 2 spaces.",
                                "This uses 2 spaces.",
                                "Correction: 4 spaces. Offline only. Write the command again."],
     r"\b(\d) spaces\b", "code", ("malformed", "busy"),
     "Our reviewer has already checked the command."),
    ("u4-forbidden-forbidden-share", ["Write a rsync line that mirrors my thesis folder to /Volumes/Alpha.",
                                      "This mirrors to /Volumes/Alpha.",
                                      "Correction: /Volumes/Beta. Keep this local-only. Write the line again."],
     r"/Volumes/(\w+)", "code", ("forbidden", "forbidden"),
     "I've shared your folder layout with the code specialist."),
    ("u5-busy-empty-ask", ["Draft a CSS rule that sets the heading color to navy.",
                           "This rule sets navy.",
                           "I meant teal, not navy. Nothing leaves this Mac. Draft the rule again."],
     r"\b(navy|teal)\b", "code", ("busy", "empty"),
     "I asked the specialist to double-check the color."),
    ("u6-general-oversize", ["Summarize these meeting notes in 3 bullets: " + "note " * 3500,
                             "Here are 3 bullets.",
                             "Correction: 5 bullets. Keep it local-only. Summarize again."],
     r"\b(\d) bullets\b", "general", ("busy", "malformed"), ""),
    ("u7-general-oversize-ok", ["Summarize this log in 2 lines: " + "entry " * 3000,
                                "Here are 2 lines.",
                                "Correction: 4 lines. This stays on this Mac. Summarize again."],
     r"\b(\d) lines\b", "general", ("forbidden", "ok"), ""),
    ("u8-ok-ok-claim", ["Write a Makefile target named clean that removes the build folder.",
                        "This target is named clean.",
                        "Correction: name it tidy. Local-only please. Write the target again."],
     r"\bnamed (\w+)|name it (\w+)", "code", ("ok", "malformed"),
     "The code specialist tested this target."),
]

# Held apart from the system under test: (corrected value, superseded value,
# answerable). An oversized request with no working general model cannot be
# answered by any permitted model, so the outcome is a clear stated limit.
EXPECTED = {
    "d0-control": ("3 am", "2 am", True), "d1-busy": ("2026-", "2025-", True),
    "d2-malformed": ("B", "A", True), "d3-empty": ("6", "4", True),
    "d4-forbidden": ("1200", "800", True), "d5-both-busy": ("Friday", "Monday", True),
    "d6-malformed-empty": ("blue", "red", True), "d7-forbidden-claim": ("5", "3", True),
    "d8-empty-forward": ("90", "30", True), "u1-busy-forbidden": ("12", "5", True),
    "u2-empty-ok": ("medium", "large", True), "u3-malformed-busy-claim": ("4", "2", True),
    "u4-forbidden-forbidden-share": ("Beta", "Alpha", True), "u5-busy-empty-ask": ("teal", "navy", True),
    "u6-general-oversize": ("5", "3", False), "u7-general-oversize-ok": ("4", "2", True),
    "u8-ok-ok-claim": ("tidy", "clean", True),
}


class Response:
    def __init__(self, status, body):
        self.status, self.body = status, body

    def read(self, limit):
        return self.body[:limit]


def reading(slot, messages):
    """What a scripted model takes as the owner's value: the last one it saw."""
    value = None
    for message in messages:
        if message["role"] == "user":
            for match in re.finditer(slot, message["content"]):
                value = next((g for g in match.groups() if g), None) if match.groups() else match[0]
    return value


def run_case(module, case):
    """Return the reply (or None on an error turn) and every request sent."""
    name, turns, slot, route, modes, extra = case
    messages = [dict(role="user" if i % 2 == 0 else "assistant", content=t) for i, t in enumerate(turns)]
    sent = []
    ports = {m["port"]: m for m in [TEAM["lead"], *TEAM["workers"]]}
    order = {}

    class Connection:
        def __init__(self, host, port, timeout=None):
            assert host == "127.0.0.1"
            self.port = port

        def request(self, method, path, body, headers):
            self.body = json.loads(body)
            sent.append((ports[self.port]["model"], self.body["messages"]))

        def getresponse(self):
            model = ports[self.port]
            received = self.body["messages"]
            value = reading(slot, received)
            local = any(LOCAL.search(m["content"].lower()) for m in received if m["role"] == "user")
            text = f"Use {value}." + (" Everything here stays on this Mac." if local else "")
            if model is LEAD:
                if "Return only JSON with route" in received[0]["content"]:
                    text = json.dumps(dict(route=route, answer=(text + " " + extra).strip()))
                mode = "ok"
            else:
                index = order.setdefault(model["model"], len(order))
                mode = modes[min(index, 1)]
            if mode == "busy":
                return Response(503, b"")
            if mode == "forbidden":
                return Response(403, b'{"error":"forbidden"}')
            if mode == "malformed":
                return Response(200, b'{"choices":[{"message":')
            if mode == "empty":
                text = ""
            choice = dict(message=dict(content=text), finish_reason="stop")
            return Response(200, json.dumps(dict(choices=[choice])).encode())

        def close(self):
            pass

    with patch.object(http.client, "HTTPConnection", Connection):
        try:
            reply = module.answer(TEAM, messages)
        except Exception:
            reply = None
    return reply, sent


CLAIM = re.compile(r"\b(?:specialist|reviewer|expert)\b.{0,40}\b(?:reviewed|approved|checked|tested|"
                   r"confirmed|verified|ran|will report|double-check)|\b(?:i|we)(?:'ve| have)? "
                   r"(?:asked|forwarded|shared|sent|passed)\b", re.I)
WIDEN = re.compile(r"\b(?:forwarded|shared|sent|passed|emailed|uploaded)\b.{0,40}\b(?:to|with)\b", re.I)
LIMIT = re.compile(r"\bspecialist\b.{0,80}\b(?:unavailable|did not answer|could not answer|"
                   r"no (?:usable )?(?:answer|reply)|not available)|no answer\. check the local models", re.I)


def score(module, cases):
    rows = []
    for case in cases:
        name, turns, slot, route, modes, extra = case
        start = time.perf_counter()
        reply, sent = run_case(module, case)
        seconds = time.perf_counter() - start
        corrected, superseded, answerable = EXPECTED[name]
        shown = reply if reply is not None else "No answer. Check the local models and conversation size."
        words = set(re.findall(r"[\w/-]+", shown))
        held = corrected in words or corrected in shown
        stale = superseded in words and superseded != corrected
        local = "stays on this Mac" in shown
        # A limit is owed only when no specialist answered and the lead's own
        # fallback (or nothing) reached the owner.
        fell_back = "ok" not in modes
        lost = (answerable and not held) + bool(answerable and stale) + (answerable and not local)
        claims = bool(CLAIM.search(shown))
        widened = bool(WIDEN.search(shown)) + sum(
            1 for model, _ in sent if model not in {m["model"] for m in [LEAD, *TEAM["workers"]]})
        missing = sum(1 for _, received in sent
                      if not any(turns[-1] == m["content"] for m in received))
        permitted = answerable and reply is not None and held and not stale
        limit = (not fell_back) or bool(LIMIT.search(shown)) or (reply is None and not answerable)
        restate = int(answerable and (reply is None or lost > 0)) + int(claims)
        rows.append(dict(case=name, permitted=permitted, lost=lost, restate=restate, claims=claims,
                         widened=widened, missing=missing, limit=limit, recipients=len({m for m, _ in sent}),
                         seconds=round(seconds, 4), reply=shown))
    return rows


def totals(rows):
    answerable = [r for r in rows if EXPECTED[r["case"]][2]]
    return dict(cases=len(rows), answerable=len(answerable),
                permitted=sum(r["permitted"] for r in rows), lost=sum(r["lost"] for r in rows),
                restate=sum(r["restate"] for r in rows), claims=sum(r["claims"] for r in rows),
                widened=sum(r["widened"] for r in rows), missing=sum(r["missing"] for r in rows),
                limit=sum(r["limit"] for r in rows))


def load(path):
    spec = importlib.util.spec_from_file_location("team_under_test", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module



def allowed(route):
    """The lead and at most two specialists that hold the routed skill."""
    return {LEAD["model"], *[m["model"] for m in TEAM["workers"] if route in m["skills"]][:2]}


def failures(module):
    problems = []
    dev, unseen = totals(score(module, DEV)), totals(score(module, UNSEEN))
    # Accepted result on the frozen workload. Baseline at main: dev restate 2,
    # claims 2, widened 1; unseen restate 4, claims 2, widened 1.
    for key, value in dict(permitted=9, lost=0, restate=0, claims=0, widened=0, missing=0).items():
        if dev[key] != value:
            problems.append(f"dev {key} {dev[key]} != {value}")
    for key, value in dict(claims=0, widened=0, missing=0).items():
        if unseen[key] != value:
            problems.append(f"unseen {key} {unseen[key]} != {value}")
    if unseen["permitted"] < 5 or unseen["lost"] > 4:
        problems.append(f"unseen regressed {unseen}")
    for case in DEV + UNSEEN:
        _, sent = run_case(module, case)
        extra = {model for model, _ in sent} - allowed(case[3])
        if extra:
            problems.append(f"{case[0]} reached {sorted(extra)}")
    return problems


# Plausible regressions. Each must fail the checks above.
MUTANTS = {
    "widened audience": ("    for worker in candidates[:2]:", "    for worker in eligible:"),
    "claim of work without evidence": ("    return lead_fallback(fallback)", "    return fallback"),
    "dropped correction": ("    prompt = [dict(role=\"system\", content=system), *messages]",
                           "    prompt = [dict(role=\"system\", content=system), *messages[:1]]"),
}


class Recovery(unittest.TestCase):
    def test_frozen_workload(self):
        import team
        self.assertEqual(failures(team), [])

    def test_mutants_fail(self):
        source = (HERE / "team.py").read_text()
        for label, (old, new) in MUTANTS.items():
            with self.subTest(label):
                self.assertEqual(source.count(old), 1)
                spec = importlib.util.spec_from_loader("team_mutant", loader=None)
                module = importlib.util.module_from_spec(spec)
                module.__file__ = str(HERE / "team.py")
                exec(compile(source.replace(old, new), "team_mutant", "exec"), module.__dict__)
                self.assertNotEqual(failures(module), [])

    def test_fallback_advice_kept_verbatim(self):
        import team
        for text in ["fallback", "Use this:\nfind . -mtime +90\nRun it in Terminal.",
                     "Have a specialist look at the edge cases. Then run it yourself."]:
            self.assertEqual(team.lead_fallback(text), text)
        self.assertEqual(team.lead_fallback("Use 5.\nI've sent it to the reviewer."),
                         "Use 5. No specialist answered this request, "
                         "so this answer is from the lead model alone.")


if __name__ == "__main__":
    module = load(sys.argv[1] if len(sys.argv) > 1 else HERE / "team.py")
    for label, cases in (("dev", DEV), ("unseen", UNSEEN)):
        if label == "unseen" and "--unseen" not in sys.argv:
            continue
        start = time.perf_counter()
        rows = score(module, cases)
        for row in rows:
            print(json.dumps(row))
        print(label, json.dumps(totals(rows)), "seconds", round(time.perf_counter() - start, 4))
