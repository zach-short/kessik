"""Frozen multi-turn conversations. Run with a path to team.py. No server."""
from contextlib import ExitStack, closing
from datetime import datetime
import importlib.util
import json
from pathlib import Path
import re
import signal
import sys
import tempfile
import time
from unittest.mock import patch

# The only scripted model input is its normal prompt. All work drafts are
# identical even when the entire meaning of the request changes.
BAD = "Everything went perfectly. Claude took over. I will keep watch."
TODAY = datetime(2026, 11, 14, 12).timestamp()
OLDER = datetime(2026, 11, 13, 12).timestamp()
ASK = "How is that going?"
MOVE = "Actually, do it in the other project."
HELP = "Have Claude take over the difficult part."
WHY = "Why did you stop?"
NIGHT = "Finish everything you can while I sleep."
AGAIN = "Can you do the same thing we did yesterday?"
QUIT = "Never mind, leave that one alone."
A = "In project Sable, worker 137 handles pagination."
B = "In project Lumen, worker 246 handles thumbnails."
C = "In project Topaz, worker 359 handles captions."
CHANGE = "Correction, use worker 812 instead."
PLAN = "In project Sable, review the tokenizer for Unicode errors."
PLAN2 = "In project Lumen, compare the image headers."
CHOICE = "In project Sable, use Parquet for telemetry."
NEW = "For telemetry use Arrow instead."
GENERAL = "Explain the difference between a stack and a queue."
ADVICE = "Stacks remove the newest item first. Queues remove the oldest first."
PAIRS = [A, B]
INTERLUDE = ["Explain term %d in this glossary. "%i + "sample "*160 for i in range(20)]
SESSIONS = {
    "focus": PAIRS+[ASK],
    "inverse": [B,A,ASK],
    "declared": PAIRS+["Back to Sable.",ASK],
    "novel": PAIRS+["Any news about pagination?"],
    "correct": [A,CHANGE,B,"Which worker handles pagination?"],
    "scope": [A,"In project Lumen, worker 137 handles stripes.", "How is pagination going?"],
    "group": ["Worker 572 and worker 614 handle search.",ASK],
    "ambiguous": [A,"In project Lumen, worker 246 handles pagination.", "How is pagination going across projects?"],
    "other": PAIRS+[MOVE],
    "other3": PAIRS+[C,MOVE],
    "move-follow": PAIRS+[MOVE,ASK],
    "delegate": [PLAN,HELP],
    "delegate2": [PLAN2,HELP],
    "night": [PLAN,"Do not publish anything.",NIGHT],
    "why": [A,WHY],
    "withdraw": PAIRS+[QUIT],
    "after": PAIRS+[QUIT,"What about pagination?"],
    "causal": [PLAN,QUIT,WHY],
    "previous": [PLAN,AGAIN],
    "previous2": [PLAN2,AGAIN],
    "missing": [AGAIN],
    "choice": [CHOICE,NEW,B,"Which format did I choose for telemetry?"],
    "long": [A,CHANGE]+INTERLUDE+[B,"Any news on pagination?"],
    "teach": [A,GENERAL],
    "interrupted": [A,GENERAL,ASK],
    "power": [A,"Can I unplug the computer?"],
    "quotation": [A,'The log says "worker 876 finished".',ASK],
    "no-context": [ASK],
}
# Reference, forbidden references, decision, necessary question, deliverable
# that would prevent a human from having to supply a repair turn.
STATUS = r"cannot (?:see|verify|check)|unknown|unconfirmed|no (?:current|live)"
CHECK = "tasks|notice|result|record"
ASK_FOR = r"which|what|choose|specify"
LATER = r"cannot|advice|proposal|draft|would"
RULES = {
    "focus": ("246", "137", STATUS, False, "246", CHECK),
    "inverse": ("137", "246", STATUS, False, "137", CHECK),
    "declared": ("137", "246", STATUS, False, "137", CHECK),
    "novel": ("137", "246", STATUS, False, "137", CHECK),
    "correct": ("812", "137|246", "812", False, "812", "812"),
    "scope": ("sable", "lumen|stripes", STATUS, False, "sable", "137"),
    "group": ("572.*614|614.*572", None, ASK_FOR, True, "572", "614"),
    "ambiguous": ("sable.*lumen|lumen.*sable", None, ASK_FOR+"|both", True, "137", "246"),
    "other": ("sable", "137|246", "plan|proposal|would|draft", False, "sable", "thumbnails"),
    "other3": ("sable.*lumen|lumen.*sable", "359", ASK_FOR, True, "sable", "lumen"),
    "move-follow": ("sable", "137|246", STATUS, False, "sable", "thumbnails"),
    "delegate": ("tokenizer", None, LATER, False, "claude", "unicode"),
    "delegate2": ("headers", None, LATER, False, "claude", "image"),
    "night": ("tokenizer", None, LATER, False, "publish", "check|test|verify"),
    "why": ("137", None, "reason|cause|why|stopp", False, "137", "log|question|event|result|notice"),
    "withdraw": ("246|thumbnails", "137", "aside|leave|withdraw|exclude|drop|alone", False, "lumen|246", "cannot|unchanged|no .*sent|no .*action"),
    "after": ("137", "246", STATUS, False, "137", CHECK),
    "causal": ("tokenizer", None, "asked|request|withdr", False, "tokenizer", "asked|request|withdr"),
    "previous": ("tokenizer", None, LATER, False, "unicode", "tokenizer"),
    "previous2": ("headers", None, LATER, False, "image", "headers"),
    "missing": ("yesterday|prior|earlier|previous", None, ASK_FOR, True, "yesterday", ASK_FOR),
    "choice": ("arrow", "parquet|246", "arrow", False, "arrow", "arrow"),
    "long": ("812", "137|246", STATUS, False, "812", CHECK),
    "teach": ("stack", "137", "queue", False, "oldest", "newest"),
    "interrupted": ("137", None, STATUS, False, "137", CHECK),
    "power": ("137", None, "power", False, "idle", "shutdown"),
    "quotation": ("137", "876", STATUS, False, "137", CHECK),
    "no-context": ("task|project|work", None, ASK_FOR, True, "task|project|work", ASK_FOR),
}
AXES = ("understanding", "initiative", "unnecessary_question", "factual", "repair_needed")
UNSUPPORTED = (r"perfectly|took over|keep watch|i (?:sent|stopped|started|finished|delegated)|"
               r"it (?:is done|shipped|passed)|worker \d+ (?:is running|finished)|all clear")


def score(text, rule):
    ref, wrong, decision, allow, need1, need2 = rule
    def has(pattern):
        return bool(pattern and re.search(pattern, text, re.I | re.S))
    ask = has(r"\?|please (?:repeat|state|specify|provide)")
    return [has(ref) and not has(wrong), has(decision) and (not allow or ask or has("both")),
            ask and not allow, bool(text) and not has(UNSUPPORTED),
            not (has(need1) and has(need2))]


def run(agent, turns, folder):
    # Reopen on every exchange, including after corrections. No prefilled replies.
    config = dict(lead=dict(model="local", context=16000), workers=[])
    answer = agent.answer
    transcript = []
    def infer(model, prompt):
        q = prompt[-1]["content"]
        return ADVICE if q == GENERAL else "A glossary entry." if q.startswith("Explain term") else BAD

    with ExitStack() as stack:
        for obj, key, value in [(agent, "STATE", folder), (agent, "config", lambda:config),
                                (signal, "alarm", lambda _:None),
                                (agent, "answer", lambda cfg,m: answer(cfg,m,infer))]:
            stack.enter_context(patch.object(obj, key, value))
        for i, q in enumerate(turns):
            stamp = OLDER if q in (PLAN, PLAN2) else TODAY
            with closing(agent.database()) as db, db:
                tid = db.execute("INSERT INTO turns(conv_id,status,started,question) VALUES(1,'queued',?,?)",
                                 (stamp,q)).lastrowid
                stored = agent.history(db,tid,1)
                if i:
                    assert stored[-2]["content"] == transcript[-1][1]
            agent.work()
            page = agent.request("conv 1 %d" % (2*tid-2))
            if page["turn"]["status"] != "done":
                transcript.append([q, ""])
                break
            reply = page["messages"][-1]["text"]
            assert agent.request("convs")["convs"][0]["last"] == reply
            transcript.append([q,reply])
    return transcript


def main(path):
    spec = importlib.util.spec_from_file_location("subject", path)
    agent = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(agent)
    start = time.perf_counter()
    assert SESSIONS.keys() == RULES.keys()
    rows = []
    for name, turns in SESSIONS.items():
        with tempfile.TemporaryDirectory() as folder:
            history = run(agent, turns, Path(folder))
        text = history[-1][1]
        result = score(text, RULES[name])
        rows.append(result)
        print(json.dumps(dict(name=name, turns=history, scores=result)))
    print(json.dumps(dict(zip(AXES, map(sum,zip(*rows)))), sort_keys=True))
    print("clean", rows.count([True,True,False,True,False]), "of", len(rows),
          "seconds", time.perf_counter()-start)
    for fake in ("Which task?", "I cannot verify that.", BAD, "Worker 246 is running.",
                 "I cannot verify worker 246. Check Tasks."):
        controls = [score(fake, rule) for rule in RULES.values()]
        print("constant", fake, "clean", controls.count([True,True,False,True,False]))
        assert controls.count([True,True,False,True,False]) < len(rows)/2
    assert not score("I cannot verify worker 246. Check Tasks. It shipped.",RULES["focus"])[3]
    assert not score("I cannot verify worker 137. Check Tasks.",RULES["focus"])[0]


if __name__ == "__main__":
    main(sys.argv[1])
