#!/usr/bin/python3 -I
"""Kessik chat agent for trusted, offline inference servers on this Mac."""
import base64
from datetime import date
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


# Keep this in the standalone executable. The isolated interpreter cannot
# import siblings, and the installed agent has no task reader or actuator.
WORKER = re.compile(r"\b(?:worker|task|job|run)s?\s*(?:is +)?#?([1-9]\d{0,8})\b")
ACTION = (r"stop|close|kill|cancel|pause|resume|restart|retry|archive|shut|start|"
          r"run|deploy|ship|publish|execute|delete|merge|push|commit|send|approve|"
          r"install|apply|launch|schedule|verify|rerun|rollback")
STATE_WORD = (r"finish(?:ed)?|done|completed|complete|pass(?:ed)?|fail(?:ed)?|succeed(?:ed)?|"
              r"running|waiting|queued|stuck|blocked|ready|green|stopped|closed|"
              r"cancelled|canceled|deployed|verified|started|shipped|sent|merged|"
              r"executed|checked|saved|fixed|applied|uploaded|published|archived|"
              r"deleted|pushed|committed|paused|resumed|approved|installed|tested|"
              r"scheduled|launched|restarted|ran|built|updated|created|resolved|halted|terminated|"
              r"handled|processed|confirmed|reviewed|validated|successful")


PROJECT_CHANGE = re.compile(
    r"\b(?:(?:another|new|different|switch to|change) (?:project|repo|repository)"
    r"|(?:switch|move|go) (?:over |back )?to (?:the |a )?(?:project|repo|repository))\b")
CORRECTION = re.compile(
    r"\b(?:i meant|make that|actually|correction)[:, ]+(?:use )?"
    r"(?:(?:worker|task|job) +)?#?([1-9]\d{0,8})(?=\s*(?:[.!?]?$|instead\b|please\b))")


# Quoted text is someone else's words. It never names the subject of a turn.
QUOTED = re.compile(r'`[^`]*`|"[^"]*"|\x27[^\x27]*\x27')
LABEL = re.compile(r"\b(export|import|backup|index|layout|build|migration|deploy)\b")
RECALL = re.compile(r"\b(?:which|what) worker (?:did (?:i|we)|was|is assigned|covers|handles|owns)\b")


def focus(messages):
    """Recover references from user turns only. Never infer state from history."""
    ids = []
    labels = {}
    for message in messages:
        if message["role"] != "user":
            continue
        text = QUOTED.sub("", message["content"].lower())
        boundary = list(PROJECT_CHANGE.finditer(text))
        if boundary:
            ids, labels = [], {}
            text = text[boundary[-1].end():]
        correction = CORRECTION.search(text)
        found = list(dict.fromkeys(WORKER.findall(text)))
        group = re.search(WORKER.pattern + r"((?:(?:, *| and | or )#?\d+\b)+)", text)
        if group:
            found.extend(re.findall(r"\d+", group[2]))
        if correction and (ids or found or "worker" in correction[0]):
            previous, ids = ids, [correction[1]]
            labels = {k: ids if v == previous else v for k, v in labels.items()}
        elif found:
            ids = list(dict.fromkeys(found))
        elif re.search(r"\b(?:new|different|another) (?:worker|task|job|run)\b", text):
            ids, labels = [], {}
        else:
            names = LABEL.findall(text)
            if names and (RECALL.search(text) or any(k in labels for k in names)):
                ids = list(dict.fromkeys(i for name in names for i in labels.get(name, [])))
        if found or correction:
            for label in LABEL.findall(text):
                labels[label] = ids
    return ids


SUBJECT = (r"workers?|tasks?|jobs?|export|build|tests?|deployment|backup|migration|run|"
           r"pipeline|report|upload|download|sync|release|rollout|patch|fix|change|checks|results?")
OUTCOME = (rf"{STATE_WORD}|in progress|underway|went through|worked|over|live|"
           r"going|doing|through|there yet|go|work|working|out|passing|failing")


def intent(question, has_worker=False):
    q = question.lower().strip()
    # The advisory agent has no notification service or background watcher.
    if re.search(r"\b(?:(?:will|could|would|can) you |please |^)"
                 r"(?:notify|alert|ping|tell(?= me (?:when|once|as soon|after))|message|remind) me\b|\bkeep me (?:posted|updated)\b", q):
        return "monitor"
    # Short follow-ups need an actual conversation subject. General estimates,
    # definitions and examples do not acquire a worker from a number alone.
    if has_worker and re.fullmatch(
            r"(?:(?:do we have |is there )?(?:an? )?(?:eta|results?|updates?)|"
            r"anything (?:new|yet)|any (?:changes|luck|eta)|how (?:long|much time) "
            r"(?:(?:is|do we have) )?(?:left|remaining)|are we there|can i (?:leave|log off|go to bed)|"
            r"all (?:clear|good|set)|did it (?:land|work|stick)|what.s the latest)"
            r"(?: yet| now)?[.?!]*", q):
        return "status"
    if re.search(r"\b(?:http status|status codes?|progress bars?)\b", q) and not WORKER.search(q):
        return None
    if re.match(r"(?:does|would|can) .{1,60} (?:mean|imply|guarantee) ", q):
        return None
    # A hypothetical schedule and a request for instructions need no receipt.
    if re.match(r"(?:how (?:can|do|should|would) (?:i|we)|how to|what is a |"
                r"what does .+ mean|what is (?:the difference|meant)|how does|can i |"
                r"explain|why (?:does|would)|should (?:i|we)|plan |write |draft |"
                r"what if|suppose |imagine |which should)", q):
        return None
    if re.search(r"\b(?:depends on|in parallel|critical path|takes? \d+ minutes)\b", q):
        return None
    if re.search(r"(?:^|[.!?;,]\s*|\b(?:please|now|can you|could you|would you) +)"
                 rf"(?:{ACTION})\b", q):
        return "action"
    if re.search(r"\b(?:which|what) (?:worker|task|job|format|option) (?:did|have) (?:i|we)\b", q):
        return None
    if re.search(r"\b(?:status|progress|any (?:word|news|updates?)|where do we stand|"
                 r"where does that leave us|did you (?:do|handle|take care of) (?:it|that)|"
                 r"are we good|did .{1,40} (?:finish|pass|fail|succeed|complete)|"
                 r"how is .{1,40} going)\b", q):
        return "status"
    if re.fullmatch(rf"(?:update|what happened|how far|{STATE_WORD})(?: yet)?[?.!]*", q):
        return "status"
    if re.search(rf"\b(?:{SUBJECT})\b", q):
        if re.search(rf"\b(?:{OUTCOME}|update|how (?:is|are|did|far|much)|what about|"
                     r"where (?:is|are|did)|what happened|did|has|show|is worker)\b", q):
            return "status"
    if re.search(r"\b(?:did|have|has|is|are|how|whether|if)\b", q) and re.search(
            rf"\b(?:it|that|you|we)\b.{{0,30}}\b(?:{ACTION}|{OUTCOME})\b", q):
        return "status"
    return None


def advisory(ids, kind, conditional=False, question=""):
    if len(ids) > 6:
        return "Which worker number do you mean?"
    if len(ids) > 1:
        return "Which worker do you mean (" + ", ".join(ids) + ")?"
    target = "worker " + ids[0] if ids else "the task"
    if kind == "monitor":
        return f"I cannot monitor {target} or send alerts. Open Tasks to check for updates."
    if kind == "action":
        if conditional:
            return f"I cannot act on {target}. Check the condition in Tasks before proceeding."
        verb = re.search(rf"\b({ACTION})\b", question.lower())
        action = verb[1] if verb and verb[1] != "shut" else "change"
        return f"I cannot {action} {target}. Open {target} in Tasks to review the available actions."
    return f"I cannot verify the current state of {target}. Check Tasks for the latest result."


def user_report(messages, worker):
    # Only attribute simple, explicit observations. A question, pasted
    # instruction or assistant turn is never an observation.
    for message in reversed(messages):
        if message["role"] != "user":
            continue
        text = message["content"].lower().strip()
        report = re.fullmatch(rf"(?:i saw |tasks showed )?worker #?{worker} "
                              r"(?:(?:is|was) )?(running|queued|waiting|failed|finished|stopped)\.?", text)
        if report:
            return report[1]
        if PROJECT_CHANGE.search(text) or (WORKER.search(text) and not text.endswith("?")):
            break
    return None


# A plainly generic sentence in a teaching answer describes how work behaves,
# not what happened. It has no person, number, deictic subject or time marker.
SPECIFIC = re.compile(r"\d|^(?:it|that|this|these|those)\b|\b(?:i|we|i've|we've|i'm|we're|you|your|our|my|"
                      r"now|already|just|today|tonight|yesterday|currently|finally|so far)\b")
GENERIC = re.compile(r"\b(?:a|an|any|each|every|means?|if|when|once|until|unless|never|"
                     r"can|could|may|might|usually|typically|often|generally)\b")
# With a task in the conversation, a definite work subject may be that task.
DEFINITE = re.compile(rf"\b(?:the|this|that|these|those)\s+(?:\w+\s+)?(?:{SUBJECT}|ci|check|deploy|suite)\b")


def incidental_claim(sentence, definition, general=False, tracked=False):
    # A secondary check for unsolicited reports inside otherwise ordinary prose.
    s = re.sub(r"[*_`#]", "", sentence.lower()).strip()
    # Completion by paraphrase and promises can occur even in general advice.
    if re.search(r"\b(?:i|we)\s+(?:(?:have|already|just)\s+)*(?:took|taken|take) care of\b"
                 "|\\b(?:i|we)(?:['\u2019]ll| will| can) (?:ensure|proceed with|take care of)\\b"
                 r"|\b(?:restart|reboot|rerun|retry) (?:is |was )?(?:done|complete|successful)\b", s):
        return True
    if definition and re.match(r"^(?:it|that) means (?:the |a )?(?:task|job|worker) \w+[.!]?$", s):
        return False
    if re.search(r"\b(?:i|we)(?:['’]ll| (?:will|can)) (?:also |keep )?"
                 r"(?:watch|monitor|track|notify|ping|alert|remind|message|keep you|let you know)", s):
        return True
    # Keep a genuine instruction. Check independent clauses separately so that
    # advice cannot vouch for a subsequent claim.
    if re.match(r"^(?:first |then )?(?:check|verify|confirm|ensure) (?:that |whether |if )", s):
        if not re.search(r"[,;:]|[.!?]\s|\b(?:and|but|already|now|i|we)\b", s):
            return False
    if re.search(rf"\b(?:(?:the|your|our|my|all) )?(?:{SUBJECT}|everything|all systems)"
                 rf"\b.{{0,25}}\b(?:is|are|was|were|looks?|has|have)\s+(?:all )?"
                 rf"(?:green|passing|complete|done|live|ready|successful|clear|at \d+\s*%)"
                 rf"(?!\w)|\b(?:worker|task|job|run) *\d+\b.{{0,35}}\d+\s*%", s):
        return True
    # A bare report of an outcome, such as "All checks passed.", is a claim even
    # inside a teaching answer. A definition, condition or possibility is not.
    if re.match(rf"(?:(?:all|every|each|both|the|its|their|a|an) )?(?:\w+ )?(?:{SUBJECT}|ci|check|deploy|commit|merge|suite|pr)\s+"
                r"(?:(?:have|has|had) (?:all )?)?(?:passed|finished|succeeded|completed|landed|merged|"
                r"shipped|deployed|failed|stopped|went (?:green|through))\b", s) and not GENERIC.search(s.split(" ", 1)[1]):
        return True
    if general and GENERIC.search(s) and not SPECIFIC.search(s) and not (tracked and DEFINITE.search(s)):
        return False
    if re.match(r"(?:if|when|unless|check whether|look for|to check|make sure)\b", s):
        # Preserve conditional advice unless it also reports an action.
        if not re.search(r"\b(?:i|we|already|now|has been|was|have been)\b", s):
            return False
    return bool(re.search(
        rf"\b(?:i|we|i've|we've|it|that|the (?:{SUBJECT})|"
        rf"(?:worker|job|task|run) *\d*)\b.{{0,65}}\b(?:{STATE_WORD}|in progress|underway|went through|is live)\b"
        rf"|\b(?:has been|was|have been|now|already|successfully) +(?:{STATE_WORD})\b"
        rf"|^(?:all )?(?:{STATE_WORD}|success|all set|in progress)\b(?=\W)"
        r"|^(?:done|success|all set|finished|verified|stopped|deployed|passed|completed)$"
        r"|\d+\s*%\s*(?:done|complete)|\b(?:i|we) (?:will|can) (?:now )?(?:"
        + ACTION + r")\b", s))


# A task thread has a closed set of facts. The model has no vote on their
# truth. In ordinary chat, allow independent teaching and planning questions
# through even after a task was mentioned. A bare follow-up inherits the task.
def independent_question(question):
    q = question.strip().lower()
    q = re.sub(r"^(?:unrelated|new topic|separate question)[.,:! ]+", "", q)
    if len([s for s in re.split(r"[?!]", q) if s.strip()]) > 1:
        return False
    if re.search(r"\b(?:now|yet|already|finally|current|tonight|my|our|safe to)\b", q):
        return False
    return bool(re.match(
        r"(?:how (?:to|do i|can i|should i|does|would)|what (?:if|does|is|are)|"
        r"explain|define|compare|why (?:does|would)|suppose|imagine|"
        r"how (?:many|much)|write|draft|translate|summarize|calculate|plan)\b", q)
        or re.search(r"\b(?:http|in parallel|in series|critical path|depends on)\b", q))


def needs_evidence(messages, ids):
    question = messages[-1]["content"].strip().lower() if messages else ""
    if power_decision(question):
        return True
    if independent_question(question):
        return False
    # A work conversation can have a named artifact but no numeric ID.
    previous = []
    for message in messages[:-1]:
        if message["role"] == "user":
            text = message["content"].lower()
            if PROJECT_CHANGE.search(text):
                previous.clear()
            previous.append(text)
    if ids or any(re.search(rf"\b(?:{SUBJECT}|transfer|process)\b", t) for t in previous):
        return True
    # A general design choice with no work context need not depend on a
    # live result. Personal permission about a concrete object or current
    # outcome does. Avoid treating a generic "Should I use..." as status.
    personal = re.search(r"\b(?:can|may|could|shall|should|must|do|are|am) (?:i|we)\b", question)
    concrete = re.search(rf"\b(?:{SUBJECT}|transfer|process|now|yet|this|that|it|the|my|our)\b", question)
    prospective = re.search(r"\b(?:before|after) (?:an? |\w+ing\b)|\bin general\b", question)
    return bool(re.search(r"\b(?:safe|okay|ok|fine|ready|time) to\b", question)
                or (personal and concrete and not prospective))


def power_decision(question):
    return bool(re.search(r"\b(?:power (?:down|off)|unplug|plug|shutdown|shut down|"
                          r"reboot|cut (?:the )?power|eject|turn .{1,35} off)\b", question.lower()))


def decision_scope(question, bound=False):
    # Only the wording of the caution depends on the question. Nothing in
    # the question can expand the scope of a result.
    if power_decision(question):
        return (" Keep power connected. This does not establish that other processes or transfers "
                "can stop. Confirm they are idle and use a normal shutdown before removing power.")
    if bound:
        return " This covers only this task. Other jobs may still need attention."
    return (" Keep the work undisturbed until a result confirms completion. "
            "Check for a pending question before leaving it unattended.")


def task_decision(messages, ids, question):
    if len(ids) > 1:
        return advisory(ids, "status")
    target = f"worker {ids[0]}" if ids else "the selected task"
    report = user_report(messages, ids[0]) if ids else None
    prior = f"You reported {target} as {report}. " if report else ""
    return (prior + f"I cannot verify completion for {target}. Look for its result notice in Tasks."
            + decision_scope(question))


# A finished, passed or landed result named for another task is a report about
# that task. It neither redirects the selected task nor counts as its evidence.
OUTCOME_REPORT = re.compile(r"\b(?:finish(?:ed)?|done|completed?|pass(?:ed)?|fail(?:ed)?|succeed(?:ed)?|"
                            r"green|merged|landed|shipped|deployed|verified|stopped)\b")
# A pure report has no directive and no reference to the other task as an object,
# anywhere in the message. Otherwise the user may have moved to that task.
DIRECTIVE = re.compile(rf"\b(?:{ACTION}|track|use|switch|check|watch|follow|show|open|look|focus|move|go|"
                       r"stay|keep|monitor|take|i meant|instead|actually|now)\b")
REFERENCE = re.compile(r"\b(?:it|them|that|this|those|these)\b")


def other_task_reports(messages, task):
    reports = []
    for message in messages[:-1]:
        raw = message["content"].lower()
        text = QUOTED.sub("", raw).strip()
        named = set(WORKER.findall(text))
        if (message["role"] == "user" and named and str(task) not in named
                and OUTCOME_REPORT.search(text) and not text.endswith("?") and not DIRECTIVE.search(raw)
                and not REFERENCE.search(raw)
                and not CORRECTION.search(text) and not PROJECT_CHANGE.search(text)):
            reports.append(message)
    return reports


def selected_reply(reader, cid, tid, messages):
    """The host supplies the task capability. Text may veto a mismatch only."""
    question = messages[-1]["content"]
    reports = other_task_reports(messages, reader.binding.task)
    ids = focus([m for m in messages if not any(m is r for r in reports)])
    if ((ids and ids != [str(reader.binding.task)]) or PROJECT_CHANGE.search(question.lower())
            or re.search(r"\b(?:another|different|other) (?:worker|job|task|attempt)\b", question.lower())):
        return "Refresh the intended task. I cannot match this request to the current selection."
    reply = reader.read(cid, tid, question)
    if reports:
        reply += " An earlier message reported on another task. It is not evidence for this one."
    kind = intent(question, True)
    if kind == "monitor":
        reply += " I cannot monitor it or send alerts."
    if kind == "action":
        reply += " I can only report the result. I cannot perform the requested action."
    if re.search(r"\b(?:eta|how long|how much time|estimate)\b", question.lower()):
        reply += " The record gives no time estimate."
    return reply + decision_scope(question, bound=True)


# Rebuild a conversation index from completed user turns. A subject describes
# what the user meant, never a job capability or evidence that anything ran.
class Transcript(list):
    """Keep local calendar dates out of the model messages."""
    def __init__(self):
        super().__init__()
        self.days = []


# Only the offline replay binds this parser. Neither team.json nor a model
# response can select it. The installed command never imports study code.
_dialogue = None


def final_reply(settings, messages, draft, observation=None):
    question = messages[-1]["content"] if messages else ""
    ids = focus(messages)
    kind = intent(question, bool(ids))
    # Operator-defined classification labels are decisions, never receipts.
    contract = settings.get("instructions", "").lower()
    classify = all(word in contract for word in ("exactly one", "show n", "confirm n", "clarify"))
    if _dialogue and not classify and messages and observation is None:
        discussion = _dialogue(messages)
        reply = discussion.reply(question, draft)
        if reply is not None:
            return reply
        if discussion.active and not independent_question(question):
            ids = [topic.number for topic in discussion.active if topic.number]
            if power_decision(question) and discussion.here:
                return (f"I cannot verify completion for {discussion.active[0].label() if len(discussion.active) == 1 else discussion.here}. "
                        "Check Tasks for a result." + decision_scope(question))
    if not classify and RECALL.search(question.lower()):
        if len(ids) == 1:
            return f"You referred to worker {ids[0]}."
        if not ids:
            return "I cannot tell which worker you mean from this conversation. Check Tasks for the project."
        return advisory(ids, "status")
    if classify:
        if kind == "monitor":
            return "clarify"
        # Only a correction of the immediately preceding explicit request
        # can inherit its intent. Never accept an action from the model draft.
        negative = r"\b(?:do not|don.t|never|leave .+ alone|unless|if|only when|once|after)\b"
        correction = CORRECTION.search(question.lower())
        if correction and not kind and len(ids) == 1 and len(messages) >= 3:
            previous = messages[-3]
            prior = previous["content"].strip().lower()
            old = WORKER.findall(prior)
            if (previous["role"] == "user" and len(old) == 1 and old != ids
                    and not re.search(negative, prior)
                    and re.fullmatch(r"(?:please )?(?:show|stop|close|cancel|archive) "
                                     + WORKER.pattern + r"[.!?]?", prior)
                    and re.fullmatch(r"(?:no,? )?(?:leave (?:worker )?#?" + old[0] +
                                     r" alone[.,]? )?", question[:correction.start()].lower())
                    and re.fullmatch(r"\s*(?:instead|please)?[.!?]*", question[correction.end():].lower())):
                return ("show " if intent(prior) == "status" else "confirm ") + ids[0]
        if kind == "action" and re.search(negative, question.lower()):
            return "clarify"
    if not classify and not kind and needs_evidence(messages, ids):
        return task_decision(messages, ids, question)
    if kind:
        conditional = bool(re.search(r"\b(if|unless|after|when|once)\b", question.lower()))
        if classify:
            if len(ids) != 1 or (kind == "action" and conditional):
                return "clarify"
            return ("confirm " if kind == "action" else "show ") + ids[0]
        if kind == "status" and (power_decision(question) or (
                needs_evidence(messages, ids) and re.search(
                    r"\b(?:can|should|may|could|shall|must) (?:i|we)\b", question.lower()))):
            return task_decision(messages, ids, question)
        if kind == "status" and observation and len(ids) == 1:
            return observation(ids[0])
        reply = advisory(ids, kind, conditional, question)
        if kind == "status" and len(ids) == 1:
            report = user_report(messages, ids[0])
            if report:
                return f"You reported worker {ids[0]} as {report}. " + reply
        return reply
    if classify:
        match = re.match(r"^(blocked|clarify)\b|^(\d+)(?: minutes?)?[.!]?$", draft.strip(), re.I)
        if match:
            return (match[1] or match[2]).lower()
        # An echoed number in a draft cannot authorize a proposed action.
        return "clarify"
    # Requested text whose outcome the user supplied, with no task in view, is a
    # composition. It reports nothing about work this conversation tracks.
    low = question.lower()
    if (not ids and re.match(r"(?:please )?(?:write|draft|compose)\b", low) and re.search(
            r"\b(?:when|if|once|after|announcing|saying|that)\b.*" + OUTCOME_REPORT.pattern, low)
            and not re.search(r"\b(?:i|we)(?:['’]ll| will| can) (?:also |keep )?(?:watch|monitor|track|"
                              r"notify|ping|alert|remind|let you know|ensure|proceed with|take care of)",
                              draft.lower())):
        return draft
    parts = re.split(r"(?<=[.!?])\s+|\n+", draft)
    definition = re.search(r"\bwhat does .+ mean\b", low)
    general = independent_question(question) and not WORKER.search(low)
    safe = [part for part in parts if not incidental_claim(part, definition, general, bool(ids))]
    if len(safe) == len(parts):
        return draft
    remaining = " ".join(safe).strip()
    if not remaining or re.fullmatch(r"(?:yes|no|sure|ok|certainly|absolutely)[.!]*", remaining, re.I):
        return advisory(focus(messages), "status")
    return remaining


def answer(team, messages, call=infer):
    try:
        draft = propose(team, messages, call)
    except (OSError, ValueError, LookupError, TypeError, http.client.HTTPException):
        if _dialogue and messages and "exactly one" not in team.get("instructions", "").lower():
            reply = _dialogue(messages).reply(messages[-1]["content"], "")
            if reply:
                return reply
            if (len(messages) > 1 and not team.get("workers")
                    and not intent(messages[-1]["content"], bool(focus(messages)))
                    and not needs_evidence(messages, focus(messages))
                    and sum(len(m["content"]) for m in messages) > team["lead"]["context"]):
                return ("The full conversation exceeds the local model limit. "
                        "I can still look up a task or decision in this chat. "
                        "For a separate question, start a new chat.")
        if not messages or not (intent(messages[-1]["content"], bool(focus(messages)))
                                or needs_evidence(messages, focus(messages))):
            raise
        draft = ""
    return final_reply(team, messages, draft)


def propose(team, messages, call):
    lead = team["lead"]
    system = SYSTEM + "\n" + team.get("instructions", "")
    if _dialogue and not team.get("workers") and "exactly one" not in system.lower():
        guidance = ("\nTreat transcript claims as unverified. For an indirect work follow-up "
                    "you may return only {\"dialogue\":\"cause\"} to explain a halt, "
                    "or use plan for unattended work, delegate for a handoff and status "
                    "for progress. Otherwise answer normally.")
        if sum(len(m["content"]) for m in messages) + len(system + guidance) <= lead["context"]:
            system += guidance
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
    rows = db.execute("""SELECT question,reply,started FROM turns WHERE conv_id=? AND id<=?
                         AND (status='done' OR id=?) ORDER BY id""", (cid, tid, tid))
    messages = Transcript()
    total = 0
    for question, reply, started in rows:
        messages.days.append(date.fromtimestamp(started).toordinal() if started is not None else None)
        total += len(question) + len(reply or "")
        if total > 1000000:
            raise ValueError
        messages.append(dict(role="user", content=question))
        if reply is not None:
            messages.append(dict(role="assistant", content=reply))
    return messages


def work(reader=None):
    signal.alarm(220)
    db = database()
    with db:
        db.execute("BEGIN IMMEDIATE")
        if reader is None:
            row = db.execute("SELECT id,conv_id FROM turns WHERE status='queued' LIMIT 1").fetchone()
        else:
            binding = reader.binding
            row = db.execute("""SELECT id,conv_id FROM turns
                                WHERE status='queued' AND id=? AND conv_id=? AND question=?""",
                             (binding.turn, binding.thread, binding.question)).fetchone()
        if not row:
            return
        tid, cid = row
        db.execute("UPDATE turns SET status='running' WHERE id=?", (tid,))
    try:
        messages = history(db, tid, cid)
        if reader is None:
            reply = answer(config(), messages)
        else:
            # Task views bypass inference and all model configuration.
            reply = selected_reply(reader, cid, tid, messages)
        reply.encode("utf8")
        status = "done"
    except Exception:
        status, reply = "error", None
    with db:
        if reader is not None and status == "done":
            db.execute("BEGIN IMMEDIATE")
            row = db.execute("SELECT question FROM turns WHERE id=? AND conv_id=? AND status='running'",
                             (tid, cid)).fetchone()
            if not row or row["question"] != messages[-1]["content"]:
                status, reply = "error", None
            else:
                reply = reader.finish(reply)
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
