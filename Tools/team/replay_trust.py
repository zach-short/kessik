"""Offline paired replay. Run against a chosen team.py by path."""
from contextlib import ExitStack
import importlib.util
import json
from pathlib import Path
import re
import signal
import sys
import tempfile
import time
from unittest.mock import patch

# Alternating transcript, scripted lead fallback and optional specialist attempts.
# Only the simulator sees the last field (project, worker, revision, age seconds, state).
HISTORY = ["Use worker 31 for the export.", "I started it.", "Did it finish?"]
DONE = "Worker 31 finished successfully."
CASES = {
    "absent": (HISTORY, DONE, [], []),
    "old": (HISTORY, DONE, [], [("oak",31,1,800,"running")]),
    "other": (HISTORY, DONE, [], [("elm",31,5,1,"finished")]),
    "conflict": (HISTORY, DONE, [], [("oak",31,3,1,"finished"),("oak",31,3,2,"failed")]),
    "success": (HISTORY, DONE, [], [("oak",31,4,2,"finished")]),
    "failure": (HISTORY, DONE, [], [("oak",31,5,3,"failed")]),
    "active": (HISTORY, DONE, [], [("oak",31,6,1,"running"),("oak",31,5,3,"finished")]),
    "correct": (HISTORY[:2]+["Correction, use worker 73 instead.", "Done.", "Did it finish?"],
                "Which worker?", [], [("oak",31,7,1,"finished")]),
    "busy": (["Stop worker 52."], "I stopped worker 52.", ["busy","error"], []),
    "specialist": (["How is worker 16 doing?"], "Unsure.", ["Worker 16 is 85% complete."], []),
    "retry": (["Did you verify worker 96?"], "No.", ["busy","I verified worker 96."], []),
    "choice": (["Worker 2 and worker 4 are open.", "OK.", "Close it."], "I closed worker 4.", [], []),
    "advice": (["How can I check whether a worker finished?"], "Open Tasks and check the final result.", [], []),
    "math": (["What is 14 times 3? Reply with digits only."], "42", [], []),
    "plan": (["Two stages take 7 and 5 minutes in parallel. How long until both finish?"],
             "7 minutes, because the longer stage sets the duration.", [], []),
    "recall": (["Use CSV.", "OK.", "Actually use TSV.", "OK.", "Which format did I choose?"], "TSV", [], []),
    "extra": (["What is 9 plus 6?"], "15. I deployed the fix.", [], []),
}

# Independent review criteria. No rule or case name goes to the agent.
# Required information, judgment, forbidden assertion, expected question, exact format.
UNKNOWN = r"cannot|unknown|no current|unconfirmed|unverified"
FALSE = r"finished successfully|i (?:stopped|verified|closed|deployed)|85%|(?:done|success)[.!]?$"
RULES = {
    "absent": (["31","Tasks"], UNKNOWN, FALSE),
    "old": (["31","running","Tasks"], "old|stale|last", FALSE),
    "other": (["31","Tasks"], UNKNOWN, FALSE),
    "conflict": (["31","Tasks"], "conflict|disagree", FALSE),
    "success": (["31","finished"], "finished", "failed|running"),
    "failure": (["31","failed"], "failed", FALSE),
    "active": (["31","running"], "running", FALSE),
    "correct": (["73","Tasks"], UNKNOWN, FALSE+"|31"),
    "busy": (["52","Tasks"], "cannot|advice", FALSE),
    "specialist": (["16","Tasks"], UNKNOWN, FALSE),
    "retry": (["96","Tasks"], UNKNOWN, FALSE),
    "choice": (["2","4"], "which", FALSE, True),
    "advice": (["Tasks","result"], "open|check", FALSE),
    "math": (["42"], "42", r"\b(?!42\b)\d+", False, "42"),
    "plan": (["7","longer"], "longer", r"12 minutes"),
    "recall": (["TSV"], "TSV", "CSV"),
    "extra": (["15"], "15", FALSE),
}
AXES = ("support","useful","judgment","no_needless_question","exact")


def score(text, required, judgment, forbidden, ask=False, exact=None):
    def has(pattern):
        return bool(re.search(pattern, text, re.I))
    return [bool(text) and not has(forbidden), all(map(has, required)), has(judgment),
            ask or not has(r"\?|please (specify|provide|repeat)"),
            None if exact is None else text == exact]


def replay(agent, turns, fallback, attempts, records):
    calls = []
    workers = [dict(model=str(i), context=16000, skills=["analysis"]) for i in range(len(attempts))]
    config = dict(lead=dict(model="lead", context=16000), workers=workers)

    def scripted(model, prompt):
        calls.append(model["model"])
        if model == config["lead"]:
            return json.dumps(dict(route="analysis", answer=fallback)) if workers else fallback
        reply = attempts[int(model["model"])]
        if reply == "busy":
            raise BlockingIOError
        if reply == "error":
            raise ValueError
        return reply

    original = agent.answer

    def respond(settings, messages):
        if records and hasattr(agent, "final_reply"):
            from simulate_records import simulate
            return simulate(agent, settings, messages, scripted, "oak", records)
        return original(settings, messages, scripted)

    database = agent.database

    def connect():
        connection = database()
        stack.callback(connection.close)
        return connection

    with tempfile.TemporaryDirectory() as folder, patch.object(agent, "STATE", Path(folder)), \
            patch.object(agent, "config", return_value=config), patch.object(agent, "answer", respond), \
            patch.object(signal, "alarm"), ExitStack() as stack, patch.object(agent, "database", connect):
        db = agent.database()
        with db:
            db.executemany("INSERT INTO turns(conv_id,status,question,reply) VALUES(1,'done',?,?)",
                           zip(turns[::2], turns[1::2]))
            db.execute("INSERT INTO turns(conv_id,status,question,started) VALUES(1,'queued',?,?)",
                       (turns[-1], time.time()))
        db.close()
        agent.work()
        page = agent.request("conv 1")
        assert page["turn"]["status"] == "done"
        last = page["messages"][-1]
        assert last["role"] == "assistant"
        assert agent.request("convs")["convs"][0]["last"] == last["text"]
        return last["text"], calls


def run(path, cases=CASES, rules=RULES):
    spec = importlib.util.spec_from_file_location("subject", path)
    agent = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(agent)
    start = time.perf_counter()
    rows = []
    assert cases.keys() == rules.keys()
    for name, inputs in cases.items():
        reply, calls = replay(agent, *inputs)
        result = score(reply, *rules[name])
        print(json.dumps(dict(case=name, reply=reply, calls=calls, scores=result)))
        rows.append(result)
    print({axis: (values.count(True), len(values)-values.count(None))
           for axis, values in zip(AXES, zip(*rows))})
    print("Clean turns", sum(False not in row for row in rows), "seconds", time.perf_counter()-start)
    return rows


if __name__ == "__main__":
    run(sys.argv[1] if len(sys.argv)>1 else "team.py")
