#!/usr/bin/python3 -I
"""Kessik chat agent for trusted, offline inference servers on this Mac."""
import base64
import http.client
import json
import os
from pathlib import Path
import re
import signal
import sqlite3
import subprocess
import sys
import time

CONFIG = Path(__file__).resolve().with_name("team.json")
STATE = Path.home() / ".kessik-team"
VERBS = ["hello", "health", "convs", "conv", "send", "turn"]
SYSTEM = ("Answer the user's latest request. Respect prior decisions and corrections. "
          "State uncertainties. You can only give advice. Never claim to have performed actions.")


def config():
    data = json.loads(CONFIG.read_text())
    workers = data.get("workers", [])
    if type(workers) is not list or len(workers) > 32:
        raise ValueError
    for m in [data["lead"], *workers]:
        if not (type(m["port"]) is int and 1024 <= m["port"] <= 65535
                and type(m["context"]) is int and 1 <= m["context"] <= 1000000
                and isinstance(m["model"], str) and m["model"].strip()):
            raise ValueError
    for m in workers:
        if not isinstance(m["skills"], list) or not all(
                re.fullmatch("[a-z][a-z0-9-]{0,39}", s) and s != "direct" for s in m["skills"]):
            raise ValueError
    return data


def infer(model, messages):
    conn = http.client.HTTPConnection("127.0.0.1", model["port"], timeout=60)
    try:
        body = dict(model=model["model"], messages=messages, max_tokens=1500, temperature=0)
        conn.request("POST", "/v1/chat/completions", json.dumps(body).encode(),
                     {"Content-Type": "application/json"})
        reply = conn.getresponse()
        if reply.status in (429, 503):
            raise BlockingIOError
        if reply.status != 200:
            raise ValueError
        result = json.loads(reply.read(262145))["choices"][0]
        text = result["message"]["content"]
        if result["finish_reason"] != "stop" or not isinstance(text, str) or not text.strip() or len(text) > 8000:
            raise ValueError
        text.encode("utf8")
        return text
    finally:
        conn.close()


def answer(team, messages, call=infer):
    lead = team["lead"]
    system = SYSTEM + "\n" + team.get("instructions", "")
    prompt = [dict(role="system", content=system), *messages]
    size = sum(len(m["content"]) for m in prompt)
    eligible = [m for m in team.get("workers", []) if size <= m["context"]]
    skills = sorted({s for m in eligible for s in m["skills"]})
    decision = (system + "\nChoose direct for routine questions. For complex work choose the most "
                "relevant skill. Return only JSON with route (direct or one of " + ", ".join(skills)
                + ') and answer (your complete fallback answer as a string).')
    if size > lead["context"]:
        # Do not send partial history or guess a specialty on an oversized request.
        candidates = [m for m in eligible if "general" in m["skills"]]
        fallback = None
    elif not skills or size + len(decision) - len(system) > lead["context"]:
        return call(lead, prompt)
    else:
        raw = call(lead, [dict(role="system", content=decision), *messages])
        try:
            # Some servers wrap a complete JSON object in one Markdown block.
            # Never extract a route embedded in commentary or a second block.
            lines = raw.strip().splitlines()
            fenced = len(lines) >= 3 and lines[0].lower() == "```json" and lines[-1] == "```"
            plan = json.loads("\n".join(lines[1:-1]) if fenced else raw)
        except ValueError:
            return raw
        if not isinstance(plan, dict) or not isinstance(plan.get("answer"), str) or not plan["answer"].strip():
            raise ValueError
        fallback = plan["answer"]
        fallback.encode("utf8")
        candidates = [m for m in eligible if plan.get("route") in m["skills"]]
    for worker in candidates[:2]:
        try:
            return call(worker, prompt)
        except (OSError, ValueError, LookupError, TypeError, http.client.HTTPException):
            continue
    if fallback is None:
        raise ValueError
    return fallback


def database():
    STATE.mkdir(mode=0o700, exist_ok=True)
    db = sqlite3.connect(STATE / "chat.sqlite")
    db.row_factory = sqlite3.Row
    db.executescript("""
        CREATE TABLE IF NOT EXISTS turns(
            id INTEGER PRIMARY KEY, conv_id INTEGER, status TEXT, started REAL,
            question TEXT, reply TEXT);
        CREATE INDEX IF NOT EXISTS history ON turns(conv_id, id);
        CREATE INDEX IF NOT EXISTS active ON turns(status);
    """)
    return db


def history(db, tid, cid):
    rows = db.execute("""SELECT question,reply FROM turns WHERE conv_id=? AND id<=?
                         AND (status='done' OR id=?) ORDER BY id""", (cid, tid, tid))
    messages = []
    total = 0
    for question, reply in rows:
        total += len(question) + len(reply or "")
        if total > 1000000:
            raise ValueError
        messages.append(dict(role="user", content=question))
        if reply is not None:
            messages.append(dict(role="assistant", content=reply))
    return messages


def work():
    signal.alarm(220)
    db = database()
    with db:
        db.execute("BEGIN IMMEDIATE")
        row = db.execute("SELECT id,conv_id FROM turns WHERE status='queued' LIMIT 1").fetchone()
        if not row:
            return
        tid, cid = row
        db.execute("UPDATE turns SET status='running' WHERE id=?", (tid,))
    try:
        reply = answer(config(), history(db, tid, cid))
        reply.encode("utf8")
        status = "done"
    except Exception:
        status, reply = "error", None
    with db:
        db.execute("UPDATE turns SET status=?,reply=? WHERE id=? AND status='running'", (status, reply, tid))


def unique(pairs):
    if len(dict(pairs)) != len(pairs):
        raise ValueError
    return dict(pairs)


class TooLarge(ValueError):
    pass


def parse(line):
    verb, *args = line.split(" ")
    if verb == "send" and len(args) == 1 and re.fullmatch("[A-Za-z0-9_-]+", args[0]):
        raw = base64.urlsafe_b64decode(args[0] + "=" * (-len(args[0]) % 4))
        if base64.urlsafe_b64encode(raw).rstrip(b"=").decode() != args[0]:
            raise ValueError
        data = json.loads(raw.decode("utf8"), object_pairs_hook=unique)
        if not isinstance(data, dict) or set(data) != {"conv", "text"}:
            raise ValueError
        cid, text = data["conv"], data["text"]
        if cid is not None and not (type(cid) is int and 1 <= cid <= 999999999):
            raise ValueError
        if not isinstance(text, str) or not text.strip():
            raise ValueError
        if len(text) > 8000:
            raise TooLarge
        text.encode("utf8")
        return verb, [cid, text]
    counts = {"hello": [0], "health": [0], "convs": [0], "conv": [1, 2], "turn": [1]}
    if len(args) not in counts.get(verb, []) or any(not re.fullmatch("[0-9]{1,9}", a) for a in args):
        raise ValueError
    return verb, list(map(int, args))


def fail(code):
    return dict(ok=False, code=code, error=code)


def send(db, cid, question):
    with db:
        db.execute("BEGIN IMMEDIATE")
        if cid is not None and not db.execute("SELECT 1 FROM turns WHERE conv_id=?", (cid,)).fetchone():
            return fail("not-found")
        if db.execute("SELECT 1 FROM turns WHERE status IN ('queued','running')").fetchone():
            return fail("busy")
        tid = db.execute("INSERT INTO turns(status,started,question) VALUES ('queued',?,?)",
                         (time.time(), question)).lastrowid
        cid = cid or tid
        db.execute("UPDATE turns SET conv_id=? WHERE id=?", (cid, tid))
    try:
        subprocess.Popen([sys.executable, "-I", str(Path(__file__).resolve()), "--work"],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
    except OSError:
        with db:
            db.execute("UPDATE turns SET status='error' WHERE id=? AND status='queued'", (tid,))
    return dict(conv=cid, turn=tid, message=2*tid-1, queued_behind=False)


def turn(row):
    if not row:
        return None
    return dict(id=row["id"], conv_id=row["conv_id"], status=row["status"],
                error="No answer. Check the local models and conversation size." if row["status"] == "error" else None)


def request(line):
    if len(line) > 16384:
        return fail("too-large")
    if line.split(" ", 1)[0] not in VERBS:
        return fail("unknown-verb")
    try:
        verb, args = parse(line)
    except TooLarge:
        return fail("too-large")
    except (ValueError, RecursionError):
        return fail("bad-request")
    if verb == "hello":
        return dict(protocol="kessik-agent", version=1, name="Local team", groups=["chat"], verbs=VERBS,
                    data=dict(leaves_machine=False, note="Chat history stays on this Mac. Local models can read the current conversation."))
    if verb == "health":
        try:
            config()
            return dict(health=dict(status="ok", detail="Team configured. Models connect on send."))
        except Exception:
            return dict(health=dict(status="down", detail="Check team.json on the Mac."))
    db = database()
    with db:
        db.execute("UPDATE turns SET status='error' WHERE status IN ('queued','running') AND started<?",
                   (time.time()-240,))
    if verb == "send":
        return send(db, *args)
    if verb == "turn":
        return dict(turn=turn(db.execute("SELECT * FROM turns WHERE id=?", args).fetchone()))
    if verb == "convs":
        rows = db.execute("""SELECT t.conv_id AS id, substr(first.question,1,80) AS title,
                             coalesce(t.reply,t.question) AS last FROM turns t
                             JOIN turns first ON first.id=t.conv_id
                             WHERE t.id IN (SELECT max(id) FROM turns GROUP BY conv_id)
                             ORDER BY t.id DESC LIMIT 50""")
        convs = []
        remaining = 1048500
        for row in rows:
            item = dict(row)
            remaining -= len(json.dumps(item, ensure_ascii=False).encode()) + 2
            if remaining < 0:
                break
            convs.append(item)
        return dict(convs=convs)
    cid = args[0]
    after = args[1] if len(args) > 1 else 0
    with db:
        db.execute("BEGIN")
        latest = db.execute("SELECT * FROM turns WHERE conv_id=? ORDER BY id DESC LIMIT 1", (cid,)).fetchone()
        if not latest:
            return fail("not-found")
        messages = []
        for tid, question, reply in db.execute(
                "SELECT id,question,reply FROM turns WHERE conv_id=? AND id>? ORDER BY id LIMIT 21",
                (cid, after//2)):
            for mid, role, text in [(2*tid-1, "user", question), (2*tid, "assistant", reply)]:
                if mid > after and text is not None:
                    messages.append(dict(id=mid, role=role, text=text))
        return dict(messages=messages[:20], more=len(messages)>20, turn=turn(latest))


if __name__ == "__main__":
    os.umask(0o077)
    if sys.argv[1:] == ["--work"]:
        work()
    else:
        try:
            result = request(os.environ.get("SSH_ORIGINAL_COMMAND", ""))
            output = json.dumps({"ok": True, **result}, ensure_ascii=False).encode()
            if len(output) >= 1048576:
                output = json.dumps(fail("too-large")).encode()
        except Exception:
            output = json.dumps(fail("internal")).encode()
        sys.stdout.buffer.write(output + b"\n")
