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


LABEL = re.compile(r"\b(export|import|backup|index|layout|build|migration|deploy)\b")
RECALL = re.compile(r"\b(?:which|what) worker (?:did (?:i|we)|was|is assigned|covers|handles|owns)\b")


def focus(messages):
    """Recover references from user turns only. Never infer state from history."""
    ids = []
    labels = {}
    for message in messages:
        if message["role"] != "user":
            continue
        text = re.sub(r'`[^`]*`|"[^"]*"|\x27[^\x27]*\x27', "", message["content"].lower())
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


def incidental_claim(sentence, definition):
    # A secondary check for unsolicited reports inside otherwise ordinary prose.
    s = re.sub(r"[*_`#]", "", sentence.lower()).strip()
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


def selected_reply(reader, cid, tid, messages):
    """The host supplies the task capability. Text may veto a mismatch only."""
    question = messages[-1]["content"]
    ids = focus(messages)
    if ((ids and ids != [str(reader.binding.task)]) or PROJECT_CHANGE.search(question.lower())
            or re.search(r"\b(?:another|different|other) (?:worker|job|task|attempt)\b", question.lower())):
        return "Refresh the intended task. I cannot match this request to the current selection."
    reply = reader.read(cid, tid, question)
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


def unquoted(text):
    if text.lstrip().startswith(("{", "[", ">")):
        return ""
    return re.sub(r'```[\s\S]*?(?:```|$)|`[^`]*`|"[^"]*"|(?<!\w)\x27[^\x27]+\x27|\u201c[^\u201d]*\u201d',
                  " ", text).strip()


def terms(text):
    return set(re.findall(r"[^\W\d_][\w-]*", text.casefold()))


# Function words and relations carry no weight when matching a topic. Names
# and subject words come from this conversation, without a catalog of tasks.
NOISE = terms("""
a an and as at by from in into for of on or the their our my your its is are was
were has have had can may do does did could would should will i you we it that
this those these one other to about with please now just only back instead also
what which why when how where who any use using choose chose prefer want like
project projects repo repository worker workers job jobs task tasks run runs
handle handles covers owns assigned track follow watch check show give tell me
update updates status news progress going doing done finish finished work working
actually correction meant make change new different another same yesterday
switch go move over again back let us talk discuss now focus select picked pick
number did say mention choose chosen earlier originally please could meant sorry
""")
SCOPE = re.compile(r"\b(?i:project|repo|repository)\s+(\w[\w.-]{0,62}\w|\w)\b"
                   r"|\b(?!(?i:in|on|for|to|the|other|new|another|different|switch)\b)([A-Z][\w.-]{0,63})\s+(?i:project|repo|repository)\b"
                   r"|\b(?i:in|for|on|to)\s+([A-Z][\w-]{0,63})\s*[:,]"
                   r"|^([A-Z][\w-]{0,63})\s*:"
                   r"|\b(?i:in|for|on|to)\s+([A-Z][\w-]{0,63})(?=\s+(?i:worker|task|job|run)\b)")
CHOICE = re.compile(r"\b(?:use|prefer|choose|chose|keep|want|default|format|decided)\b")
REVISE = re.compile(r"\b(?:actually|correction|instead|meant|replace|rather)\b")
NEGATE = re.compile(r"\b(?:not|never|without|avoid|no|except|don.t)\b")
WITHDRAW = re.compile(r"\b(?:withdraw|disregard|forget|ignore|drop|skip|exclude|leave|spare|scratch)\b")
REQUEST = re.compile(r"^(?:(?:please|also|then|now|and) +|(?:can|would|could) you +)*"
                     r"(?:review|compare|prepare|test|audit|investigate|inspect|analyze|"
                     r"check|fix|design|build|update|refactor|implement|"
                     r"add|create|rename|remove|move|port|debug|" + ACTION + r")\b")


class Topic:
    def __init__(self, project, number, text, day):
        self.project = project
        self.number = number
        clean = " ".join(text.split()).strip(" .,;:")
        self.text = clean if len(clean) <= 180 else clean[:177] + "..."
        self.words = terms(self.text) - NOISE - terms(project)
        self.day = day
        self.excluded = False

    def label(self):
        parts = [self.project, "worker " + self.number if self.number else ""]
        if self.text and (not self.number or self.words):
            parts.append('"' + self.text + '"')
        return ", ".join(p for p in parts if p) or "this request"


class Dialogue:
    def clear(self):
        self.projects = {}
        self.here = ""
        self.active = []
        self.latest = {}
        self.topics = []
        self.decisions = []
        self.limits = {}
        self.pending = None

    def __init__(self, messages):
        self.clear()
        days = iter(getattr(messages, "days", ()))
        for m in messages:
            if m["role"] != "user":
                continue
            day = next(days, None)
            text = unquoted(m["content"])
            # A list of assignments has no unique singular referent.
            clauses = re.split(r"[;.\n]+\s*|\s+and\s+(?=(?:in |project |worker |task |job ))",
                               text.rstrip(". "), flags=re.I)
            if len(clauses) > 1 and all(WORKER.search(c.lower()) for c in clauses):
                group = []
                for clause in clauses:
                    self.consume(clause, day)
                    group.extend(self.active)
                self.select(list(dict.fromkeys(group)))
            else:
                self.consume(text, day)
            # Stop on an excessive number of distinct subjects. Silent
            # eviction would turn an ambiguous request into a false match.
            if len(self.topics) + len(self.decisions) + len(self.projects) > 2048:
                self.mode = "overflow"
                break

    def scope(self, text):
        names = []
        for match in SCOPE.finditer(text):
            name = next(g for g in match.groups() if g).strip(".")
            if (name.casefold() not in NOISE | {"claude", "no", "note"}
                    or (len(name) == 1 and name.isupper())):
                names.append(self.projects.setdefault(name.casefold(), name))
        if "projects" in terms(text) and "?" not in text:
            for word in re.findall(r"\b[A-Z][\w-]{1,63}\b", text):
                if word.casefold() not in NOISE | {"both", "two", "three", "claude"}:
                    names.append(self.projects.setdefault(word.casefold(), word))
        if not names and (WORKER.search(text.lower()) or REQUEST.match(text.lower())):
            tail = re.search(r"\b(?:in|for|on) ([A-Z][\w-]{1,63})[.?!]?$", text)
            if tail and tail[1].casefold() not in NOISE:
                names.append(self.projects.setdefault(tail[1].casefold(), tail[1]))
        if not names:
            names = [self.projects[w] for w in re.findall(r"[\w-]+", text.casefold()) if w in self.projects]
        return list(dict.fromkeys(names))

    def select(self, topics):
        self.active = topics
        if topics and len({t.project for t in topics}) == 1:
            self.here = topics[0].project
            self.latest[self.here] = topics

    def find(self, pool, words, names):
        scored = [(len(t.words & words), t) for t in pool
                  if (not names or t.project in names)]
        high = max((n for n, _ in scored), default=0)
        if high:
            return [t for n, t in scored if n == high]
        return []

    def move(self, source, names, day):
        if len(names) != 1 or len(source) != 1 or not source[0].words or source[0].excluded:
            self.pending = (source, names)
            self.mode = "destination"
            return
        # A change of project transfers the requested work, never its ID,
        # observation, permissions or a claim of completion.
        item = Topic(names[0], "", source[0].text, day)
        self.topics.append(item)
        self.select([item])
        self.pending = None
        self.mode = "move"

    def bind(self, ids, local, day, reference_only):
        """An explicit ID can introduce a subject or return to one."""
        selected = []
        segments = re.split(r"[,;.]\s*|\band\s+(?=(?:worker|job|task|run)\b)", local)
        by_id = {n: clause for clause in segments for n in WORKER.findall(clause)}
        for number in ids:
            old = [t for t in self.topics if t.number == number and t.project == self.here]
            if old:
                selected.append(old[-1])
                continue
            segment = by_id.get(number, "")
            label = WORKER.sub("", segment)
            label = re.sub(r"^(?:\s*(?:use|track|follow|watch|show|check|for|the|"
                           r"handles?|covers|owns|runs|is|does|on|with)\b)+", "", label).strip()
            if reference_only or not terms(label) - NOISE:
                label = ""
            item = Topic(self.here, number, label, day)
            self.topics.append(item)
            selected.append(item)
        self.select(selected)

    def consume(self, text, day):
        self.mode = None
        self.changed = False
        if not text:
            return
        q = text.casefold().strip(" .!?")
        words = terms(q)
        kind = intent(q, bool(self.active))
        revise = REVISE.search(q)
        lookup = RECALL.search(q) or (words & {"what", "which"} and
                                      words & {"choose", "chose", "decide", "prefer", "decision", "format"})
        if not lookup and independent_question(q) and not kind and not (
                REQUEST.match(q) and SCOPE.search(text) and "?" not in text):
            return
        names = self.scope(text)
        if (self.pending and not self.pending[1] and not names
                and re.fullmatch(r"[A-Z][\w-]{1,63}", text.rstrip("."))
                and q not in NOISE):
            names = [self.projects.setdefault(q, text.rstrip("."))]
        if self.pending and len(names) == 1 and (not self.pending[1] or names[0] in self.pending[1]):
            if not (words - NOISE - set(self.projects)) and "?" not in text:
                self.move(self.pending[0], names, day)
                return
        relative = "other" in words and words & {"project", "repo", "repository"}
        redirect = words & {"move", "do", "instead", "there", "apply", "switch", "put", "use"}
        if not NEGATE.search(q) and redirect and (
                relative or (revise and names and not WORKER.search(q) and "?" not in text)):
            targets = [p for p in self.projects.values() if p != self.here] if relative else names
            self.move(self.active, targets, day)
            return
        if relative or (PROJECT_CHANGE.search(q) and not names):
            options = [p for p in self.projects.values() if p != self.here] if relative else []
            if len(options) == 1:
                names = options
            elif relative:
                self.mode = "scope"
                self.options = options
                return
            else:
                self.clear()
        if len(names) == 1:
            self.here = names[0]
            self.active = self.latest.get(self.here, [])
        content = SCOPE.sub("", text).strip(" :,;. ")
        content = re.sub(r"^(?:in|for|on|to)\s*[,;:]\s*", "", content, flags=re.I)
        if names:
            content = re.sub(r"\s+(?:in|for|on) " + re.escape(self.here) + "$", "", content)
        local = content.casefold()
        ids = list(dict.fromkeys(WORKER.findall(q)))
        group = re.search(WORKER.pattern + r"((?:(?:, *| and | or )#?\d+\b)+)", q)
        if group:
            ids = list(dict.fromkeys(ids + re.findall(r"\d+", group[2])))
        correction = CORRECTION.search(q)
        if correction and self.active and not (words & {"not", "never"}):
            ids = [correction[1]]
            revise = True
        negative = NEGATE.search(q)
        if len(self.active) > 1 and not ids:
            ordinal = words & {"former", "first", "latter", "last", "second"}
            if len(ordinal) == 1:
                order = ordinal.pop()
                self.select([self.active[0 if order in ("first", "former") else
                                         1 if order == "second" else -1]])
            else:
                narrowed = [t for t in self.active if t.number and q.strip("# ") == t.number]
                if narrowed:
                    self.select(narrowed)
        withdraw = (WITHDRAW.search(q) and (words & {"alone", "out", "aside", "it", "that", "one", "untouched"}
                    or ids or self.active) and "?" not in text and not kind)
        if negative and "mind" in words:
            withdraw = True
        if ids:
            self.pending = None
            if (revise and len(ids) == len(self.active) == 1 and not negative
                    and self.active[0].number and "?" not in text):
                self.active[0].number = ids[0]
                self.changed = True
            else:
                self.bind(ids, local, day, bool(kind or "?" in text or negative or withdraw))
        else:
            cues = words - NOISE - set(self.projects)
            if lookup and not RECALL.search(q):
                found = self.find(self.decisions, cues, names)
                if not found:
                    found = [t for t in self.decisions if t.project == self.here][-1:]
                if found:
                    self.mode = "recall"
                    self.choices = found
                    return
            found = self.find(self.topics, cues, names)
            if found and (lookup or kind or "?" in text or withdraw or len(cues) <= 2):
                self.select(found)
            elif len(names) > 1:
                self.select([t for p in names for t in self.latest.get(p, [])])
            elif "other" in words and not relative and len(self.active) == 1:
                options = [t for t in self.topics if t not in self.active and not t.excluded]
                if options:
                    self.select(options)
            if lookup and not found and RECALL.search(q) and cues and not names:
                self.mode = "unknown"
                return
        if withdraw and not revise:
            self.mode = "withdraw"
            self.pending = None
            if len(self.active) == 1:
                self.active[0].excluded = True
            return
        if "why" in words and (kind or words & {"stop", "stopping", "pause", "quit", "halt"}):
            self.mode = "cause"
            return
        if "yesterday" in words and words & {"again", "same", "repeat", "redo", "like", "reuse"}:
            self.mode = "repeat"
            self.choices = [t for t in self.topics if day and t.day == day-1
                            and not t.excluded and t.text and (not names or t.project in names)]
            return
        if negative and kind != "status" and not lookup and "?" not in text and not correction:
            limit = " ".join(text.split())
            if len(limit) > 160:
                limit = "the full restriction in your earlier request"
            self.limits.setdefault(self.here, []).append(limit)
            self.mode = "limit"
            return
        if (words & {"delegate", "assign", "handoff"} or
                ("claude" in words and words & {"take", "ask", "let", "have", "to", "get", "give"})):
            self.mode = "delegate"
            return
        if words & {"overnight", "sleep", "asleep", "unattended"} and words & {
                "everything", "all", "finish", "continue", "work", "keep", "complete", "do", "run"}:
            self.mode = "plan"
            return
        if lookup or ids or kind or "?" in text:
            return
        if CHOICE.search(local) or (revise and self.decisions):
            item = Topic(self.here, "", content, day)
            previous = [t for t in self.decisions if t.project == self.here]
            if revise and previous:
                old = self.find(previous, item.words, []) or previous[-1:]
                if len(old) == 1:
                    item.words.update(old[0].words)
                    self.decisions.remove(old[0])
            self.decisions.append(item)
            self.mode = "decision"
        elif (REQUEST.match(local) or (names and terms(local) - NOISE - set(self.projects)
                                       and not self.active and len(names) == 1)):
            item = Topic(self.here, "", content, day)
            self.topics.append(item)
            self.select([item])
            self.pending = None
            self.mode = "request"

    def reply(self, question, draft):
        q = unquoted(question).casefold()
        words = terms(q)
        kind = intent(q, bool(self.active))
        mode = self.mode
        if power_decision(question):
            return None
        if mode == "overflow":
            return "Too many subjects to resolve safely. Which task should a new conversation cover?"
        # A model may suggest a response type for an unfamiliar expression.
        # It cannot supply names, facts, permissions or a state transition.
        if not mode and not kind and self.active and not independent_question(q):
            try:
                hint = json.loads(draft, object_pairs_hook=unique)
                if (type(hint) is dict and list(hint) == ["dialogue"]
                        and hint["dialogue"] in ("cause", "plan", "delegate", "status")):
                    mode = hint["dialogue"]
            except (ValueError, RecursionError):
                pass
        if not mode and draft.lstrip().startswith("{") and '"dialogue"' in draft:
            if not kind and (not self.active or independent_question(q)):
                return "Which task or project do you mean? I can only advise."
        if mode == "scope":
            if self.options:
                return "Which project do you mean, " + " or ".join(self.options[:5]) + "?"
            return "Which other project do you mean?"
        if mode == "destination":
            _, options = self.pending
            if not options:
                return "Which project should the plan target?"
            if len(options) > 1:
                return "Which project should the plan target, " + " or ".join(options[:5]) + "?"
            return "Which part of the work should the plan cover in " + options[0] + "?"
        if mode in ("repeat", "recall"):
            if not self.choices:
                return ("I have no single request from yesterday in this conversation. "
                        "Which task should the plan cover?")
            if len(self.choices) > 1:
                return "Which did you mean, " + " or ".join(t.label() for t in self.choices[:4]) + "?"
            subject = self.choices[0].label()
            if mode == "repeat":
                return (f"Yesterday you mentioned {subject}. I can draft the same steps. "
                        "I cannot confirm that work ran or repeat it from chat. "
                        "Check the earlier result in Tasks before starting again.")
            return "You specified " + subject + "."
        if mode == "decision":
            if (not self.here and len(self.decisions) == 1 and not self.active
                    and draft and not incidental_claim(draft, False)):
                return None
            return "Your preference for this conversation is " + self.decisions[-1].label() + "."
        if mode == "limit":
            return "I will keep that restriction in the plan. I cannot change a running task."
        if mode == "unknown":
            return "I cannot tell which worker you mean from this conversation. Check Tasks for the project."
        if not mode and not kind and independent_question(q):
            return None
        if not self.active:
            if mode == "withdraw":
                return "I will leave that request aside. I cannot stop any running work."
            if self.here:
                if kind or mode:
                    return f"Which task in {self.here} do you mean?"
                return f"The project in focus is {self.here}."
            if mode in ("delegate", "plan", "cause") or (kind == "status" and
                    words & {"that", "this"} and not words & {"worker", "job", "task"}):
                return "Which task or project do you mean? I can advise but cannot start or stop work."
            return None
        if len(self.active) > 1:
            if (not mode and not self.here and all(t.number and not t.project for t in self.active)):
                return None
            return "Which task do you mean, " + " or ".join(t.label() for t in self.active[:4]) + "?"
        topic = self.active[0]
        subject = topic.label()
        limits = self.limits.get(topic.project, [])
        constraint = (" Your stated limits include " + " / ".join(limits[-3:])) if limits else ""
        if mode == "withdraw":
            return (f"I will leave {subject} out of the plan. "
                    "I cannot stop a running task. I sent no command.")
        if mode == "cause":
            if topic.excluded:
                return (f"You asked me to leave {subject} alone. That applies to this plan. "
                        "I cannot verify that a worker stopped.")
            return (f"I can only advise. I cannot verify that {subject} stopped or why. "
                    "Check its last event and any pending question in Tasks before retrying.")
        if topic.excluded and not RECALL.search(q):
            return (f"You asked to leave {subject} alone. It stays outside the plan. "
                    "I cannot verify its state. Check Tasks for the last result.")
        if mode == "request" and not self.here and draft and not incidental_claim(draft, False):
            return None
        if mode in ("move", "request"):
            return (f"Proposed plan for {subject}. Check the current files and agreed scope first. "
                    "I cannot start work or transfer approval." + constraint)
        if mode == "delegate":
            recipient = "Claude" if "claude" in words else "the reviewer"
            return (f"I cannot assign work from chat. Draft for {recipient} on {subject}. "
                    "Isolate the hardest unresolved step, reproduce the problem and propose "
                    "a small change with a test. Wait for approval before editing." + constraint)
        if mode == "plan":
            if "everything" in words or "all" in words:
                others = [t for t in self.topics if t != topic and t.project == topic.project
                          and not t.excluded]
                if others:
                    subject += " and " + ", ".join(t.label() for t in others[:3])
            return (f"I cannot run or monitor work overnight. Proposed plan for {subject}. "
                    "Check for a pending question or an existing result first. "
                    "Limit work to approved changes, test each change and save the results. "
                    "Pause at any missing approval." + constraint)
        if RECALL.search(q) and topic.number:
            return ("You referred to " + subject + ".") if topic.project else (
                "You referred to worker " + topic.number + ".")
        if kind in ("action", "monitor") and topic.number:
            prefix = f"In {topic.project}, " if topic.project else ""
            return prefix + advisory([topic.number], kind, bool(words & {"if", "unless", "after", "when", "once"}), q)
        if kind in ("action", "monitor"):
            return f"I cannot act on or monitor {subject}. Review the available actions in Tasks."
        if topic.project or not topic.number or mode == "status":
            if self.changed:
                return f"The revised reference is {subject}. I cannot verify its state."
            if not kind and not mode and not q.rstrip().endswith("?"):
                return f"The current subject is {subject}. I cannot verify its state from chat."
            return (f"I cannot verify the current state of {subject}. "
                    "Check its latest result and pending questions in Tasks.")
        return None


def final_reply(settings, messages, draft, observation=None):
    question = messages[-1]["content"] if messages else ""
    ids = focus(messages)
    kind = intent(question, bool(ids))
    # Operator-defined classification labels are decisions, never receipts.
    contract = settings.get("instructions", "").lower()
    classify = all(word in contract for word in ("exactly one", "show n", "confirm n", "clarify"))
    if not classify and messages and observation is None:
        discussion = Dialogue(messages)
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
    parts = re.split(r"(?<=[.!?])\s+|\n+", draft)
    definition = re.search(r"\bwhat does .+ mean\b", question.lower())
    safe = [part for part in parts if not incidental_claim(part, definition)]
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
        if messages and "exactly one" not in team.get("instructions", "").lower():
            reply = Dialogue(messages).reply(messages[-1]["content"], "")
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
    if not team.get("workers") and "exactly one" not in system.lower():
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
