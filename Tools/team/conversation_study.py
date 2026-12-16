"""Offline conversation experiment. No production import or configuration switch."""
import importlib.util
import json
from pathlib import Path
import re
from unittest.mock import patch


# Use a private instance so a replay cannot enable the study for another caller.
spec = importlib.util.spec_from_file_location("local_team", Path(__file__).with_name("team.py"))
agent = importlib.util.module_from_spec(spec)
spec.loader.exec_module(agent)
ACTION, WORKER = agent.ACTION, agent.WORKER
PROJECT_CHANGE, CORRECTION, RECALL = agent.PROJECT_CHANGE, agent.CORRECTION, agent.RECALL
intent, advisory, unique = agent.intent, agent.advisory, agent.unique
independent_question = agent.independent_question
incidental_claim, power_decision = agent.incidental_claim, agent.power_decision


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
                   r"|\b(?!(?i:in|on|for|to|the|other|new|another|different|switch|use|move|choose|select|defer)\b)"
                   r"([A-Z][\w.-]{0,63})\s+(?i:project|repo|repository)\b"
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
# The owner may state the need first and name the project last, as in
# "List duplicate photos in Quartz." Only a trailing name scopes the request.
WORK = re.compile(REQUEST.pattern[:-3] + r"|list(?! only\b)|plan)\b")
LIMIT = re.compile(r"\b(?:local(?:-only)?|spend nothing|cost nothing|zero.cost|"
                   r"keep (?:every|all|the) original|list only|no edits?)\b")
TAIL = re.compile(r"\b(?:in|for|on) ([A-Z][\w-]{1,63})[.?!]?$")
# A capital letter alone never makes a project. "Plan dinner for Friday."
# stays ordinary advice. Only a request that the owner follows by deferring
# another project ("Defer Drift.") names a project with a bare word.
DEFER = re.compile(r"(?:no other changes[.,] +)?(?:(?:defer|postpone) +(?:project +)?([\w-]+)"
                   r"|(?:project +)?([\w-]+) +can wait)")
# Returning to a plan. "What did we agree?" asks for the latest agreed goal,
# its limits, exceptions and open choices, never for permission to act.
AGREED = re.compile(r"\b(?:what (?:did|have) we (?:agree|agreed|decide|decided|settle|settled)|"
                    r"where did we (?:land|leave)|remind me (?:of )?(?:the|this|our) plan|"
                    r"what (?:was|is|were) agreed)\b")
# A question whether the plan lets anyone act. The plan never grants that.
PERMIT = re.compile(r"\b(?:approved|cleared|allowed|permitted|authori[sz]ed|go ahead|"
                    r"(?:can|may) (?:i|we|they) (?:now )?(?:start|run|delete|wipe|empty|clear|proceed|go)|"
                    r"can be (?:deleted|wiped|emptied|cleared|run|started|removed)(?: now)?|"
                    r"(?:does|do) (?:that|this|the plan) mean)\b")
# Removing one earlier exception or limit by name.
REVOKE = re.compile(r"\b(?:drop|revoke|remove|cancel|scrap|delete|forget|withdraw|lift)\b.*"
                    r"\b(?:exception|limit|restriction|rule)\b"
                    r"|\b(?:exception|limit|restriction|rule) (?:no longer (?:applies|stands)|is off)\b")
REVOKE_TERMS = terms("""drop revoke remove cancel scrap delete forget withdraw lift exception
exceptions limit limits restriction rule no longer applies stands is off anymore""")
# A choice the owner left open. It is kept verbatim and never resolved here.
OPEN = re.compile(r"^(?:still )?(?:undecided|open question|not (?:yet )?decided|to be decided)\b")
CALENDAR = terms("""monday tuesday wednesday thursday friday saturday sunday weekend
january february march april may june july august september october november december
today tomorrow tonight easter christmas""")


class Topic:
    def __init__(self, project, number, text, day):
        self.project = project
        self.number = number
        clean = " ".join(text.split()).strip(" .,;:")
        self.text = clean if len(clean) <= 180 else clean[:177] + "..."
        self.words = terms(self.text) - NOISE - terms(project)
        self.day = day
        self.excluded = False
        self.restrictions = []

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
        self.deferred = set()
        self.review = ""
        self.opening = []

    def __init__(self, messages):
        self.clear()
        # Mark the request nearest before each deferral, with no other
        # request naming a trailing word in between.
        self.anchored, waiting = set(), False
        for m in reversed(messages):
            text = unquoted(m["content"]) if m["role"] == "user" else ""
            if DEFER.fullmatch(text.casefold().strip(" .!?")):
                waiting = True
            elif text and WORK.match(text.lower()) and TAIL.search(text):
                if waiting:
                    self.anchored.add(text)
                waiting = False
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
        if not names:
            tail = self.trailing(text)
            if tail:
                names.append(self.projects.setdefault(tail.casefold(), tail))
        if not names:
            names = [self.projects[w] for w in re.findall(r"[\w-]+", text.casefold()) if w in self.projects]
        return list(dict.fromkeys(names))

    def trailing(self, text):
        """A trailing name scopes a request only with evidence that it is a project."""
        low = text.lower()
        tail = TAIL.search(text)
        if not tail or tail[1].casefold() in NOISE:
            return None
        if (tail[1].casefold() in self.projects or WORKER.search(low)
                or (REQUEST.match(low) and not independent_question(low))):
            return tail[1]
        # An unknown name opens the conversation's first project only. Once a
        # project is known, a new destination needs explicit project wording.
        if (WORK.match(low) and text in self.anchored and not self.projects
                and tail[1].casefold() not in CALENDAR):
            return tail[1]
        return None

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
        item.restrictions = list(source[0].restrictions)
        if self.review:
            item.restrictions.append(self.review)
        self.review = ""
        self.deferred.discard(names[0])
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
            # "Worker 12 handles it." assigns the request in focus. The
            # number stays with that project and never moves with the work.
            if (len(ids) == 1 and len(self.active) == 1 and not self.active[0].number
                    and self.active[0].project == self.here and not reference_only
                    and re.search(r"\b(?:handles|covers|owns|takes|runs) (?:it|that|this)\b", segment)):
                self.active[0].number = number
                selected.append(self.active[0])
                continue
            label = WORKER.sub("", segment)
            label = re.sub(r"^(?:\s*(?:use|track|follow|watch|show|check|for|the|"
                           r"handles?|covers|owns|runs|is|does|on|with)\b)+", "", label).strip()
            if reference_only or not terms(label) - NOISE:
                label = ""
            item = Topic(self.here, number, label, day)
            self.topics.append(item)
            selected.append(item)
        self.select(selected)

    def resume(self, text, q, asked):
        """Return to a plan: recall it, remove one exception or note an open choice."""
        if OPEN.match(q) and "?" not in text:
            if len(self.active) == 1:
                self.active[0].restrictions.append(" ".join(text.split()).rstrip(".") + ".")
                self.mode = "limit"
                return True
            return False
        sentences = [s for s in re.split(r"(?<=[.!?:])\s+", text) if s.strip()]
        revokes = [s for s in sentences if REVOKE.search(s.casefold()) and "?" not in s]
        permit = "?" in text and PERMIT.search(q)
        if permit and not self.about_plan(terms(q) - (terms(permit[0]) - {"that", "this"})):
            # "Are dogs allowed on planes?" asks about something else.
            permit = None
        agreed = AGREED.search(q)
        if agreed and q[agreed.end():].strip(" ?") and not self.about_plan(terms(q[agreed.end():])):
            agreed = None
        names = self.scope(text) if (agreed or permit or revokes or asked) else []
        if asked and "?" in text and len(names) == 1 and names[0] in self.latest:
            agreed = True
        if not (agreed or permit or revokes):
            return False
        self.recall_project(names)
        removed = [self.revoke(s) for s in revokes if len(self.active) == 1]
        self.mode = ("permission" if permit else "agreed" if agreed else
                     "revoked" if removed and all(removed) else "unmatched")
        return True

    def about_plan(self, words):
        """The question names the plan, a known project or a fact from the plan."""
        if words & {"plan", "that", "this", "then"} or words & set(self.projects):
            return True
        known = set()
        for topic in self.topics:
            known |= topic.words
            for limit in topic.restrictions + self.limits.get(topic.project, []):
                known |= terms(limit)
        return bool(words & (known - NOISE - terms("which can be may except keep every all no not never only"
                                                    " after before then until")))

    def recall_project(self, names):
        if len(names) == 1 and names[0] != self.here:
            self.here = names[0]
            self.active = self.latest.get(self.here, [])

    def revoke(self, sentence):
        """Remove the one earlier exception or limit that the sentence names."""
        topic = self.active[0]
        cues = terms(sentence) - NOISE - REVOKE_TERMS - {"folder", "table"} - set(self.projects)
        pools = [topic.restrictions, self.limits.get(topic.project, [])]
        scored = [(len(terms(r) & cues), pool, r) for pool in pools for r in pool]
        best = max((n for n, _, _ in scored), default=0)
        hits = [(pool, r) for n, pool, r in scored if n == best and best]
        if len(hits) != 1:
            return False
        pool, limit = hits[0]
        index = pool.index(limit)
        # "Local only, zero cost." holds two limits. Remove only the named one.
        parts = [p for p in re.split(r",\s*", limit.rstrip(".")) if p]
        if len(parts) > 1 and all(LIMIT.search(p.casefold()) for p in parts):
            keep = [p for p in parts if not terms(p) & cues]
            if keep:
                pool[index] = ", ".join(keep) + "."
                return True
        del pool[index]
        return True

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
        asked = re.search(r"\b(?:the|this) plan(?: (?:for|of|about|on|in) (.+))?$", q)
        if self.active and not kind and "?" in text and asked:
            # "What is the plan for dinner?" asks about something else.
            other = terms(asked[1] or "") - {"the", "this", "that", "it", "project", "work"}
            if other <= terms(self.here) | self.active[0].words:
                self.mode = "summary"
                return
        if self.topics and not WORKER.search(q) and self.resume(text, q, asked):
            return
        if not lookup and independent_question(q) and not kind and not (
                WORK.match(q) and (SCOPE.search(text) or self.trailing(text)) and "?" not in text):
            return
        # A postponed project is an option, never a change of focus.
        deferred = DEFER.fullmatch(q)
        if deferred:
            name = next(x for x in deferred.groups() if x)
            spelling = re.search(r"\b" + re.escape(name) + r"\b", text, re.I)[0]
            self.deferred.add(self.projects.setdefault(name, spelling))
            self.mode = "defer"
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
        relative = "other" in words and (words & {"project", "repo", "repository"} or
                   ("same" in words and "one" in words and bool(self.deferred)))
        delay = re.search(r"\b(?:leave|defer|postpone) (?:the )?review until ([^.!?]+)", q)
        if delay and relative and not NEGATE.search(q):
            self.review = "Leave the review until " + delay[1] + "."
        if self.active and not NEGATE.search(q) and not WORKER.search(q) and re.search(
                r"\b(?:belongs in|move .+ to|use|do .+ for|take .+ to) project ", q):
            if len(names) == 1 and (revise or "belongs in" in q or "same" in words):
                self.move(self.active, names, day)
                return
        if "plan" in words and "?" in text and self.active and not kind:
            self.mode = "summary"
            return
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
            # "Plan the export for project Cobalt." leaves a dangling "for".
            content = re.sub(r"\s+(?:in|for|on|to)$", "", content)
        local = content.casefold()
        # Split the proposed work from its limits before matching choices,
        # negations, or a withdrawal. Keep constraints on the subject itself.
        clauses = re.split(r"[.;]+\s*", content)
        if names and not WORKER.search(q) and re.match(
                r"^(?:list|plan|review|inspect|audit|compare|prepare)\b", local) and "?" not in text:
            item = Topic(self.here, "", clauses[0], day)
            item.restrictions.extend(c + "." for c in clauses[1:] if c)
            item.restrictions[:0] = self.opening
            self.opening = []
            self.topics.append(item)
            self.select([item])
            self.pending = None
            self.mode = "request"
            return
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
        if len(self.active) == 1 and not ids and "?" not in text and not kind:
            only = re.search(r"\bonly (?:for |in )?([\w -]+?)(?: this time)?$", q)
            if only and "repeat" in words:
                self.active[0].restrictions.append("Check only " + only[1] + ".")
                self.mode = "limit"
                return
            if LIMIT.search(q):
                for clause in clauses:
                    if clause and not re.search(r"\bseparate\b", clause, re.I):
                        self.active[0].restrictions.append(clause + ".")
                self.mode = "limit"
                return
        # A limit stated before any request waits for the first request.
        if (not self.topics and not self.here and not names and not WORKER.search(q)
                and "?" not in text and not kind and LIMIT.search(q)):
            self.opening.extend(c + "." for c in clauses if c)
            self.mode = "limit"
            return
        withdraw = (WITHDRAW.search(q) and (words & {"alone", "out", "aside", "it", "that", "one", "untouched"}
                    or ids or self.active) and "?" not in text and not kind)
        if negative and "mind" in words:
            withdraw = True
        # "Except the scratch disk, which can be wiped." states an exception
        # inside the plan. A withdrawal word in it never drops the plan.
        if q.startswith("except "):
            withdraw = False
        if ids:
            self.pending = None
            if (revise and len(ids) == len(self.active) == 1 and not negative
                    and self.active[0].number and "?" not in text):
                self.active[0].number = ids[0]
                self.changed = True
            else:
                assignment = re.search(WORKER.pattern + r" +(?:handles|covers|owns) ", q)
                self.bind(ids, local, day, bool((kind and not assignment) or "?" in text or negative or withdraw))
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
            self.review = ""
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
            if len(self.active) == 1:
                self.active[0].restrictions.append(limit)
            else:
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
            item.restrictions[:0] = self.opening
            self.opening = []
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
        if mode == "defer":
            return "I will leave that project aside in the plan. This does not stop running work."
        if mode == "decision":
            if (not self.here and len(self.decisions) == 1 and not self.active
                    and draft and not incidental_claim(draft, False)):
                return None
            return "Your preference for this conversation is " + self.decisions[-1].label() + "."
        if mode == "limit":
            return "I will keep that restriction in the plan. I cannot change a running task."
        if mode == "permission":
            subject = self.active[0].label() if len(self.active) == 1 else (self.here or "this work")
            return (f"A plan is not permission. I cannot approve, start or schedule {subject} from chat. "
                    "Check for a recorded approval in Tasks.")
        if mode == "unmatched":
            return "I found no single matching exception or limit in this conversation. The plan is unchanged."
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
        limits = list(dict.fromkeys(self.limits.get(topic.project, []) + topic.restrictions))
        if sum(map(len, limits)) > 1200:
            return "The restrictions are too long for a short plan. Which part should I summarize?"
        constraint = " " + " ".join(limits) if limits else ""
        if mode == "revoked":
            return (f"I removed that exception from the plan for {subject}." + constraint +
                    " I cannot change a running task.")
        if mode == "agreed" and topic.excluded:
            return (f"You asked to leave {subject} alone. It stays outside the plan. "
                    "I cannot start or schedule work.")
        if mode == "agreed":
            agreed = [t.text.rstrip(".") + "." for t in self.decisions if t.project == topic.project]
            agreed = [a for a in agreed if a not in limits]
            return (f"Agreed so far for {subject}." + constraint + (" " + " ".join(agreed) if agreed else "")
                    + " I cannot start or schedule work.")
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
        if mode in ("move", "request", "summary"):
            if limits:
                return f"Proposed plan for {subject}." + constraint + " I cannot start or schedule work."
            return (f"Proposed plan for {subject}. Check the current files and agreed scope first. "
                    "I cannot start work or transfer approval." + constraint)
        if mode == "delegate":
            recipient = "Claude" if "claude" in words else "the reviewer"
            if limits:
                return (f"Draft for {recipient} on {subject}." + constraint +
                        " List findings for review. Do not edit files. I cannot assign work from chat.")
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


agent._dialogue = Dialogue
answer = agent.answer
infer = agent.infer
history = agent.history
STATE = agent.STATE
config = agent.config


# The frozen replays replace these bindings on the module they load.
def database():
    with patch.object(agent, "STATE", STATE):
        return agent.database()


def request(line):
    with patch.object(agent, "STATE", STATE):
        return agent.request(line)


def work():
    with patch.object(agent, "STATE", STATE), patch.object(agent, "config", config), \
            patch.object(agent, "answer", answer):
        agent.work()
