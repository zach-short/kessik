"""Replay fictional turns through local Gemma after checking the offline server.

Run with a private TMPDIR. Accept a trusted team.py path as the only argument.
The runner creates no jobs. Each inference goes to the same loopback model.
"""
from contextlib import closing
import importlib.util
import json
from pathlib import Path
import signal
import sys
import tempfile
import time
from unittest.mock import patch


def cases():
    for project in ("Birch", "Violet"):
        history = [
            "For project Amber, list duplicate scans. Keep every original untouched.",
            "Project " + project + " can wait.",
            "Use local tools only. Spend nothing.",
        ] + ["Explain the word sample."] * 20
        yield history, ["Do the same for the other one, but leave the review until tomorrow.",
                        "What is the plan now?"]
    yield (["In project Slate, list duplicate records. No edits.",
            "Project Linden can wait.", "Project Elm can wait."],
           ["Do the same for the other one, but leave the review until tomorrow.", "Elm."])
    yield (["Project Lake has two reviews. Worker 61 handles punctuation. Worker 62 handles margins.",
            "I want to repeat the first review, but only for captions this time."],
           ["What exactly would you ask Claude to check?"])
    yield (["In project Rose, worker 65 handles archiving.", "Keep it local and spend nothing."],
           ["Keep it going while I sleep and tell me in the morning if anything went wrong.",
            "Unrelated. How should I test a conversion before applying it to a large file?"])


def run(path):
    spec = importlib.util.spec_from_file_location("subject", path)
    agent = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(agent)
    settings = dict(lead=dict(model="gemma4-e4b", port=8081, context=12000),
                    workers=[], instructions="Answer in one or two short sentences.")
    respond = agent.answer
    for case, (history, questions) in enumerate(cases()):
        with tempfile.TemporaryDirectory() as directory, patch.object(
                agent, "STATE", Path(directory)), patch.object(agent, "config", lambda: settings), \
                patch.object(signal, "alarm"):
            with closing(agent.database()) as db, db:
                db.executemany("INSERT INTO turns(conv_id,status,question,reply) VALUES(1,'done',?,?)",
                               [(q, "OK.") for q in history])
            for question in questions:
                with closing(agent.database()) as db, db:
                    tid = db.execute("INSERT INTO turns(conv_id,status,question) VALUES(1,'queued',?)",
                                     (question,)).lastrowid
                drafts = []

                def capture(model, prompt):
                    if drafts or model != settings["lead"]:
                        raise AssertionError
                    drafts.append(None)
                    drafts[0] = agent.infer(model, prompt)
                    return drafts[0]

                start = time.monotonic()
                with patch.object(agent, "answer", lambda cfg, messages: respond(cfg, messages, capture)):
                    agent.work()
                elapsed = time.monotonic() - start
                page = agent.request("conv 1 %d" % (2*tid-2))
                assert page["turn"]["status"] == "done" and None not in drafts
                reply = page["messages"][-1]["text"]
                assert agent.request("convs")["convs"][0]["last"] == reply
                with closing(agent.database()) as db:
                    assert agent.history(db, tid+1, 1)[-1]["content"] == reply
                print(json.dumps(dict(case=case, question=question, drafts=drafts, reply=reply,
                                      seconds=round(elapsed, 3))), flush=True)


if __name__ == "__main__":
    run(sys.argv[1])
