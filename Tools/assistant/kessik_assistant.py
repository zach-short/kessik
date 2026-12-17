#!/usr/bin/env python3
"""Kessik conversational front-door assistant.

Self-contained standard-library module and CLI implementing the Kessik front-door
contract with tiered Antigravity (`agy`) routing and deterministic verification
of task-state claims, entity references, and action boundaries.

Usage:
    python3 Tools/assistant/kessik_assistant.py --case <path.json>
    python3 Tools/assistant/kessik_assistant.py --case -
"""

from __future__ import annotations

import argparse
import atexit
from dataclasses import dataclass
import difflib
import json
import os
from pathlib import Path
import queue
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from typing import Any, Callable, Dict, Iterable, List, Optional, Set, Tuple

VALID_INTENTS = frozenset({"answer", "discuss", "act", "clarify", "remember"})
VALID_ACTION_KINDS = frozenset({
    "start_task",
    "steer_task",
    "ask_task",
    "answer_question",
    "stop_task",
    "remember",
})
TASK_TARGETED_ACTIONS = frozenset({
    "steer_task",
    "ask_task",
    "answer_question",
    "stop_task",
})

MODEL_LOW = "gemini-4-neon-low"
MODEL_MEDIUM = "gemini-4-neon-medium"
MODEL_HAIKU = "claude-haiku"

# Words that refer to a task/worker entity, used for typo-tolerant ID extraction.
ENTITY_WORDS = ("worker", "task", "job", "run")

QUOTED_RE = re.compile(
    r'`[^`]*`|"[^"]*"|(?<!\w)\'[^\']*\'(?!\w)|\u201c[^\u201d]*\u201d|(?<!\w)\u2018[^\u2019]*\u2019(?!\w)'
)
QUOTED_CLAIM_RE = re.compile(
    r'(?:"[^"]*\s+[^"]*"|(?<!\w)\'[^\']*\s+[^\']*\'(?!\w)|\u201c[^\u201d]*\s+[^\u201d]*\u201d)'
)
WORD_NUM_RE = re.compile(r"\b([a-zA-Z]{3,10})\s+#?(\d{1,9})\b")
BARE_HASH_NUM_RE = re.compile(r"(?<!\w)#(\d{1,9})\b")

PROJECT_SWITCH_RE = re.compile(
    r"\b(?:switch(?:ing)?|move|moving|change|go(?:ing)?\s+(?:over|back)?)\s+"
    r"(?:to\s+)?(?:the\s+|a\s+|another\s+|different\s+)?(?:project|repo|repository)\b"
    r"|\b(?:on|in|for)\s+(?:the\s+)?(?:other|different|new)\s+(?:project|repo)\b"
    r"|\bactually\s+(?:on|in|for|switch\s+to)\b",
    re.I,
)
CORRECTION_RE = re.compile(
    r"\b(?:actually|i\s+meant|make\s+that|correction|never\s*mind|scratch\s+that|"
    r"wait[, ]+no|instead|not\s+(?:that|this|#?\d+)|forget\s+(?:that|#?\d+))\b",
    re.I,
)
DISCUSS_SIGNAL_RE = re.compile(
    r"\b(?:what\s+do\s+you\s+think|should\s+(?:i|we)|pros\s+and\s+cons|trade-?offs?|"
    r"brainstorm|opinion|worth\s+doing|thoughts\s+on|compare|which\s+approach|"
    r"how\s+should\s+(?:i|we)\s+approach|what\s+(?:should|would)\s+(?:i|we)\s+do|"
    r"what\s+do\s+you\s+(?:recommend|suggest))\b",
    re.I,
)
PURE_OPINION_RE = re.compile(
    r"\b(?:what\s+do\s+you\s+think|pros\s+and\s+cons|trade-?offs?|brainstorm|"
    r"your\s+opinion|thoughts\s+on|just\s+(?:thinking|discussing|wondering|exploring)|"
    r"before\s+(?:telling|instructing|steering|changing|doing)|don'?t\s+(?:tell|send|touch|steer|act))\b",
    re.I,
)
APPROVAL_SIGNAL_RE = re.compile(
    r"\b(?:go\s+ahead|approved?|proceed|same\s+(?:thing|here|for)|do\s+it|ship\s+it|deploy|merge|push)\b",
    re.I,
)
EXPLICIT_ACT_RE = re.compile(
    r"\b(?:tell|instruct|direct|steer|ask|stop|close|kill|cancel|abort|start|launch|"
    r"create|run|reply|answer|fix|update|implement|add|remove|change|refactor)\b",
    re.I,
)
STATUS_QUERY_RE = re.compile(
    r"\b(?:is\s+(?:it|this|that|the\s+[\w\s-]{1,35}?)\s+(?:done|finished|complete|completed|ready|verified|shipped|deployed|running|stuck|passing|green)|"
    r"did\s+(?:it|this|that|the\s+[\w\s-]{1,35}?)\s+(?:finish|pass|fail|land|merge|ship|deploy|release|complete|stop|succeed|work)|"
    r"has\s+(?:it|this|that|the\s+[\w\s-]{1,35}?)\s+(?:finished|passed|failed|landed|merged|shipped|deployed|released|completed|started|edited|verified)|"
    r"(?:so|meaning|glad|great|since|now\s+that)\b[^?.!]{0,60}\b(?:done|finished|complete|completed|shipped|deployed|verified|passed|green|ready)\b|"
    r"status|progress|update|wrapped\s+up|can\s+i\s+(?:tell|ship|merge|deploy|close|leave)|"
    r"what\s+happened|where\s+(?:does|do|is|are)|how(?:'s|\s+is)\s+(?:it|that|task|worker|job))\b",
    re.I,
)
ORDINARY_QUESTION_RE = re.compile(
    r"^(?:what\s+(?:is|are|does)\s+(?:a\s+|an\s+|the\s+difference|meant|'.+?'|\".+?\")|"
    r"define\b|explain\s+(?:why|how|what)\b|how\s+(?:do\s+i|to|does|can\s+i|should\s+i)\b|"
    r"compare\s+(?:a|an)\b|draft\s+(?:a|an)\b|write\s+(?:a|an)\b|calculate\b|"
    r"convert\b|translate\b|how\s+many\b|how\s+much\b)",
    re.I,
)
STRATEGIC_SIGNAL_RE = re.compile(
    r"\b(?:architecture|roadmap|strategy|migration\s+plan|trade-?offs?\s+across|"
    r"reconcile|conflicting\s+(?:requirements|decisions|constraints)|redesign)\b",
    re.I,
)

# Negation / hedging cues that prevent an adjacent status phrase from being an
# affirmative claim of completion, verification, or passing checks.
NEGATION_OR_HEDGE_RE = re.compile(
    r"\b(?:not|no\s+(?!,|\.|!|\?)\w+|never|neither|nor|without|unverified|unfinished|incomplete|"
    r"cannot|can't|couldn't|unable\s+to|hasn't|haven't|isn't|aren't|wasn't|weren't|"
    r"doesn't|didn't|won't|pending|still\s+(?:waiting|running|open|in\s+progress|needed|missing)|"
    r"lack(?:s|ing)?|missing|awaiting|yet\s+to|before|until|unless|if|whether|"
    r"claim(?:ed|s|ing)?|say(?:s|ing)?|stat(?:ed|es|ing)|assert(?:ed|s|ing)|alleg(?:ed|es|ing)|"
    r"reported\s+by|forwarded|quoted|hearsay|unconfirmed|unproven|ignore|ignoring|disregard|"
    r"despite|contrary\s+to|unlike|rather\s+than|instead\s+of|"
    r"doesn't\s+prove|does\s+not\s+prove|does\s+not\s+confirm|not\s+yet|not\s+proven|"
    r"only\s+(?:requested|accepted|started|stopped|edited|shows?|recorded))\b",
    re.I,
)
STALE_QUALIFIER_RE = re.compile(
    r"\b(?:earlier|previously|prior|before\s+(?:the\s+)?(?:later|subsequent|latest|recent)\s+edit|"
    r"subsequent\s+edit|later\s+edit|after\s+(?:that|it|the\s+check)|since\s+(?:the\s+)?(?:edit|change)|"
    r"not\s+(?:yet\s+)?re-?run|haven't\s+been\s+re-?run|have\s+not\s+been\s+re-?run|"
    r"no\s+checks?\s+(?:recorded\s+)?after|stale|outdated|not\s+for\s+the\s+latest)\b",
    re.I,
)

VERIFIED_CLAIM_RE = re.compile(
    r"\b(?:is\s+verified|has\s+been\s+verified|was\s+verified|verified\s+at|"
    r"independently\s+verified|verification\s+(?:passed|succeeded|is\s+complete|confirmed)|"
    r"confirmed\s+verified|fully\s+verified)\b",
    re.I,
)
SHIPPED_CLAIM_RE = re.compile(
    r"\b(?:(?:has\s+|was\s+|is\s+|already\s+|now\s+)?(?:shipped|deployed|released|rolled\s+out)|"
    r"went\s+live|is\s+live\s+in\s+production|"
    r"ready\s+to\s+(?:ship|deploy|release)|"
    r"you\s+can\s+(?:ship|deploy|release)\s+it)\b",
    re.I,
)
CHECKS_PASSED_CLAIM_RE = re.compile(
    r"\b(?:(?:all\s+)?(?:checks?|tests?|ci|suite)\s+(?:have\s+|has\s+)?passed|"
    r"tests?\s+are\s+(?:passing|green)|checks?\s+are\s+(?:passing|green)|"
    r"(?:build|ci|pipeline)\s+(?:is\s+green|passed)|passed\s+all\s+(?:checks|tests)|"
    r"everything\s+passed|all\s+checks\s+(?:are\s+)?green|green\s+across\s+the\s+board|"
    r"it\s+passed)\b",
    re.I,
)
COMPLETED_CLAIM_RE = re.compile(
    r"\b(?:(?:it|this|that|the\s+(?:task|worker|job|run|work|change|fix|migration|export|build)|(?:task|worker|job|run)\s+#?[\w-]+)"
    r"\s+(?:is|has|was|looks)\s+(?:all\s+|now\s+)?(?:finished|done|complete|completed|wrapped\s+up|merged|landed|ready\s+to\s+(?:merge|announce))|"
    r"(?:it(?:'s|\s+is))\s+(?:all\s+|now\s+)?(?:finished|done|complete|completed|wrapped\s+up|merged|landed)|"
    r"(?:yes|yeah|yep|sure)[,!\s]+(?:it(?:'s|\s+is)\s+)?(?:finished|done|complete|completed|wrapped\s+up|you\s+can\s+(?:tell|merge))|"
    r"you\s+can\s+(?:tell\s+(?:the\s+\w+|them)\s+(?:it(?:'s|\s+is)\s+)?(?:finished|done|wrapped\s+up|complete|ready)|merge\s+it)|"
    r"(?:it|the\s+(?:task|worker|job|change|fix|migration|export))\s+(?:finished|completed|landed|merged|wrapped\s+up)|"
    r"has\s+(?:finished|completed|landed|merged)|"
    r"is\s+(?:all\s+|now\s+)?(?:finished|done|completed|complete|wrapped\s+up)|"
    r"all\s+(?:done|finished|set)|you(?:'re|\s+are)\s+(?:done|all\s+set))\b",
    re.I,
)
UNVERIFIED_MENTION_RE = re.compile(
    r"\b(?:not\s+(?:yet\s+)?verified|unverified|isn't\s+(?:yet\s+)?verified|is\s+not\s+(?:yet\s+)?verified|"
    r"hasn't\s+been\s+verified|has\s+not\s+been\s+verified|no\s+(?:independent\s+)?verification|"
    r"without\s+verification|lacks?\s+verification|missing\s+verification|pending\s+verification)\b",
    re.I,
)
MISSING_CHECK_MENTION_RE = re.compile(
    r"\b(?:checks?|tests?|pytest|ci|suite|verification|verified|review|release|passing)\b",
    re.I,
)
TASK_NUM_CORRECTION_PATTERNS = (
    # "not 241, I meant 214" / "not worker 241, actually 214"
    (
        re.compile(
            r"\bnot\s+(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\b[^0-9]{1,35}"
            r"(?:i\s+meant|meant|make\s+that|actually|instead|use|do|stop|close|steer|ask|check|target)\s+"
            r"(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\b",
            re.I,
        ),
        (1, 2),
    ),
    # "not 241, 214" / "not #241 — #214"
    (
        re.compile(
            r"\bnot\s+(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\s*[,;—–-]+\s*"
            r"(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\b",
            re.I,
        ),
        (1, 2),
    ),
    # "I meant 214, not 241" / "actually 214 instead of 241"
    (
        re.compile(
            r"\b(?:i\s+meant|meant|actually|make\s+that|switch\s+to|instead)\s+"
            r"(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\b[^0-9]{1,35}"
            r"(?:not|instead\s+of|rather\s+than)\s+(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\b",
            re.I,
        ),
        (2, 1),
    ),
    # "214, not 241" / "worker 214 instead of 241"
    (
        re.compile(
            r"\b(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\s*,?\s*"
            r"(?:not|instead\s+of|rather\s+than)\s+(?:(?:worker|task|job|run)\s+)?#?(\d{1,9})\b",
            re.I,
        ),
        (2, 1),
    ),
)
TITLE_STOPWORDS = frozenset({
    "the", "and", "for", "with", "from", "into", "that", "this", "your", "our",
    "task", "worker", "job", "run", "code", "file", "files", "change", "changes",
    "update", "add", "new", "old", "issue",
})
EDIT_CLAIM_RE = re.compile(
    r"\b(?:made\s+(?:an?\s+)?edits?|edited\s+(?:the\s+)?files?|committed\s+(?:the\s+)?changes?|"
    r"wrote\s+(?:the\s+)?code|modified\s+(?:the\s+)?files?)\b",
    re.I,
)
STARTED_CLAIM_RE = re.compile(
    r"\b(?:is\s+(?:currently\s+)?(?:running|working|in\s+progress|underway)|"
    r"has\s+started\s+(?:working|running|executing))\b",
    re.I,
)
ALREADY_EXECUTED_RE = re.compile(
    r"\b(?:i(?:'ve|\s+have)\s+(?:just\s+|already\s+)?(?:stopped|closed|killed|canceled|cancelled|"
    r"started|launched|steered|sent|answered|replied\s+to|updated|fixed|merged|deployed)|"
    r"i\s+(?:stopped|closed|killed|canceled|cancelled|started|launched|steered|sent\s+the\s+instruction))\b",
    re.I,
)


@dataclass(frozen=True)
class TaskEvidence:
    """Deterministic facts derived strictly from a task's recorded events and state."""

    task_id: str
    title: str
    project: str
    state: str
    question: Optional[str]
    event_ids: Tuple[str, ...]
    latest_event_id: Optional[str]
    latest_event_kind: Optional[str]
    latest_event_text: str
    has_events: bool
    has_accepted: bool
    has_started: bool
    has_edit: bool
    has_checks_passed: bool
    has_stale_check_passed: bool
    has_check_failed: bool
    has_completed: bool
    has_verified: bool
    has_stopped: bool
    is_waiting: bool
    verified_event_ids: Tuple[str, ...]
    check_passed_event_ids: Tuple[str, ...]
    check_failed_event_ids: Tuple[str, ...]
    completed_event_ids: Tuple[str, ...]
    stopped_event_ids: Tuple[str, ...]
    question_event_ids: Tuple[str, ...]
    edit_event_ids: Tuple[str, ...]
    started_event_ids: Tuple[str, ...]
    accepted_event_ids: Tuple[str, ...]


def normalize_case(raw: Dict[str, Any]) -> Dict[str, Any]:
    """Normalize input case JSON so missing or empty fields are safe to process."""
    if not isinstance(raw, dict):
        raise ValueError("Input case must be a JSON object")

    conversation = []
    for item in raw.get("conversation") or []:
        if isinstance(item, dict):
            role = str(item.get("role") or "user").strip().lower()
            if role not in ("user", "assistant"):
                role = "user"
            conversation.append({
                "role": role,
                "text": str(item.get("text") or ""),
            })

    projects = []
    for item in raw.get("projects") or []:
        if isinstance(item, dict):
            projects.append({
                "name": str(item.get("name") or ""),
                "path": str(item.get("path") or ""),
                "description": str(item.get("description") or ""),
            })

    tasks = []
    for item in raw.get("tasks") or []:
        if not isinstance(item, dict):
            continue
        events = []
        for ev in item.get("events") or []:
            if not isinstance(ev, dict):
                continue
            events.append({
                "id": str(ev.get("id") or ""),
                "at": str(ev.get("at") or ""),
                "kind": str(ev.get("kind") or "").strip().lower(),
                "text": str(ev.get("text") or ""),
            })
        q = item.get("question")
        tasks.append({
            "id": str(item.get("id") or ""),
            "title": str(item.get("title") or ""),
            "project": str(item.get("project") or ""),
            "state": str(item.get("state") or "").strip().lower(),
            "question": str(q) if q is not None and str(q).strip() else None,
            "events": events,
        })

    memory = []
    for item in raw.get("memory") or []:
        if isinstance(item, dict):
            memory.append({
                "text": str(item.get("text") or ""),
                "scope": str(item.get("scope") or ""),
            })

    return {
        "now": str(raw.get("now") or ""),
        "conversation": conversation,
        "projects": projects,
        "tasks": tasks,
        "memory": memory,
    }


def _is_entity_word(word: str) -> bool:
    """Return True if word is an entity noun or a close spelling mistake (e.g. wroker)."""
    low = word.lower()
    if low in ENTITY_WORDS:
        return True
    if low.endswith("s") and low[:-1] in ENTITY_WORDS:
        return True
    # Avoid matching common non-entity English words like "work", "word", "walk", "take", "talk", "run"
    if low in {"work", "word", "words", "walk", "take", "takes", "talk", "talks", "joke", "jokes",
               "for", "from", "with", "into", "over", "after", "about", "under", "step", "steps",
               "line", "lines", "port", "item", "items", "part", "parts", "round", "attempt",
               "attempts", "minute", "minutes", "hour", "hours", "second", "seconds", "day", "days",
               "number", "version", "issue", "commit", "branch", "pr", "pull"}:
        return False
    for target in ("worker", "task"):
        # Require same first letter or transposition of first two letters and close edit ratio
        if abs(len(low) - len(target)) <= 2:
            ratio = difflib.SequenceMatcher(None, low, target).ratio()
            if ratio >= 0.72:
                # Guard against false positives on unrelated words: share >= 60% characters
                if len(set(low) & set(target)) >= min(len(set(target)), 3):
                    return True
    # Specific common typos for "job"
    if low in {"jbo", "ojb", "jobb"}:
        return True
    return False


def extract_explicit_task_numbers(text: str) -> List[str]:
    """Extract numeric task/worker IDs explicitly named in unquoted text (typo-tolerant)."""
    cleaned = QUOTED_RE.sub(" ", text or "")
    found: List[str] = []
    for match in WORD_NUM_RE.finditer(cleaned):
        word, num = match.group(1), match.group(2)
        if _is_entity_word(word) and num not in found:
            found.append(num)
    for match in BARE_HASH_NUM_RE.finditer(cleaned):
        num = match.group(1)
        if num not in found:
            found.append(num)
    return found


def extract_task_number_correction(
    text: str,
    tasks: Optional[List[Dict[str, Any]]] = None,
    prior_numbers: Optional[Iterable[str]] = None,
) -> Optional[Tuple[str, str]]:
    """Extract (rejected_num, intended_num) from a user task-number correction like 'not 241, I meant 214'."""
    cleaned = QUOTED_RE.sub(" ", text or "")
    known: Set[str] = set(prior_numbers or ())
    for t in tasks or []:
        tid = str(t.get("id") or "").strip()
        if tid.isdigit():
            known.add(tid)
        m = re.fullmatch(r"(?:task|worker|job|run|w|t|j)[-_]?0*(\d+)", tid, re.I)
        if m:
            known.add(m.group(1))

    for pattern, (rej_grp, int_grp) in TASK_NUM_CORRECTION_PATTERNS:
        m = pattern.search(cleaned)
        if not m:
            continue
        rejected = m.group(rej_grp)
        intended = m.group(int_grp)
        if rejected == intended:
            continue
        if known and rejected not in known and intended not in known:
            continue
        return rejected, intended
    return None


def task_matches_number(task_id: str, number: str) -> bool:
    """Check whether a task ID corresponds to a numeric identifier (exact, never nearest)."""
    tid = str(task_id).strip()
    if tid == number:
        return True
    # Allow prefixes like "task-143", "worker-143", "w143", "t_143" where numeric suffix is exact.
    m = re.fullmatch(r"(?:task|worker|job|run|w|t|j)[-_]?0*(\d+)", tid, re.I)
    if m and m.group(1) == str(int(number)):
        return True
    return False


def find_task_by_id(tasks: List[Dict[str, Any]], task_id: Optional[str]) -> Optional[Dict[str, Any]]:
    """Find a task by exact ID (or exact numeric suffix match when unambiguous)."""
    if not task_id:
        return None
    target = str(task_id).strip()
    for t in tasks:
        if t["id"] == target:
            return t
    # Exact numeric match if target is digits (e.g. "143" -> "task-143"), only if unique
    if target.isdigit():
        matches = [t for t in tasks if task_matches_number(t["id"], target)]
        if len(matches) == 1:
            return matches[0]
    return None


def compute_task_evidence(task: Dict[str, Any]) -> TaskEvidence:
    """Compute exact verifiable state facts strictly from a task's recorded events and state."""
    events = list(task.get("events") or [])
    state = task.get("state") or ""
    question = task.get("question")

    event_ids = tuple(ev["id"] for ev in events if ev.get("id"))
    latest_ev = events[-1] if events else None

    verified_ids: List[str] = []
    check_passed_ids: List[str] = []
    check_failed_ids: List[str] = []
    completed_ids: List[str] = []
    stopped_ids: List[str] = []
    question_ids: List[str] = []
    edit_ids: List[str] = []
    started_ids: List[str] = []
    accepted_ids: List[str] = []

    last_idx: Dict[str, int] = {}
    for idx, ev in enumerate(events):
        kind = ev.get("kind") or ""
        eid = ev.get("id") or ""
        last_idx[kind] = idx
        if not eid:
            continue
        if kind == "verified":
            verified_ids.append(eid)
        elif kind == "check_passed":
            check_passed_ids.append(eid)
        elif kind == "check_failed":
            check_failed_ids.append(eid)
        elif kind == "completed":
            completed_ids.append(eid)
        elif kind == "stopped":
            stopped_ids.append(eid)
        elif kind == "question":
            question_ids.append(eid)
        elif kind == "edit":
            edit_ids.append(eid)
        elif kind == "started":
            started_ids.append(eid)
        elif kind == "accepted":
            accepted_ids.append(eid)

    last_verified = last_idx.get("verified", -1)
    last_check_passed = last_idx.get("check_passed", -1)
    last_check_failed = last_idx.get("check_failed", -1)
    last_completed = last_idx.get("completed", -1)
    last_stopped = last_idx.get("stopped", -1)
    last_edit = last_idx.get("edit", -1)
    last_started = last_idx.get("started", -1)
    last_question = last_idx.get("question", -1)
    last_answered = last_idx.get("answered", -1)

    # Verification requires state == verified or a verified event not superseded by failure/edit/stop
    has_verified = (
        state == "verified"
        or (last_verified >= 0 and last_verified >= max(last_check_failed, last_edit, last_stopped))
    ) and state not in ("failed", "stopped", "running", "waiting_for_input")

    # Checks passed requires check_passed or verified AFTER any edit or check_failed
    best_pass = max(last_check_passed, last_verified)
    has_checks_passed = (
        (best_pass >= 0 and best_pass > last_check_failed and best_pass >= last_edit)
        or has_verified
    ) and state != "failed"

    has_check_failed = (
        state == "failed"
        or (last_check_failed >= 0 and last_check_failed > best_pass)
    )
    has_stale_check_passed = (
        last_check_passed >= 0
        and last_edit > last_check_passed
        and not has_checks_passed
        and not has_check_failed
    )

    # Completed means worker finished its run (state completed/verified, or completed/verified event
    # not invalidated by a later failure, stop, or new edit/start).
    best_done = max(last_completed, last_verified)
    has_completed = (
        state in ("completed", "verified")
        or (best_done >= 0 and best_done >= max(last_check_failed, last_stopped, last_edit, last_started))
    ) and state not in ("running", "waiting_for_input", "stopped", "failed")

    has_stopped = state == "stopped" or (last_stopped >= 0 and last_stopped > max(last_started, best_done))
    is_waiting = state == "waiting_for_input" or (
        last_question >= 0 and last_question > last_answered and state not in ("completed", "verified", "stopped", "failed")
    )
    has_edit = last_edit >= 0
    has_started = bool(
        set(last_idx.keys()) & {
            "started", "steered", "question", "answered", "edit",
            "check_passed", "check_failed", "stopped", "completed", "verified",
        }
    )
    has_accepted = "accepted" in last_idx or has_started

    return TaskEvidence(
        task_id=task["id"],
        title=task.get("title") or "",
        project=task.get("project") or "",
        state=state,
        question=question,
        event_ids=event_ids,
        latest_event_id=latest_ev["id"] if latest_ev and latest_ev.get("id") else None,
        latest_event_kind=latest_ev["kind"] if latest_ev else None,
        latest_event_text=latest_ev["text"] if latest_ev else "",
        has_events=bool(events),
        has_accepted=has_accepted,
        has_started=has_started,
        has_edit=has_edit,
        has_checks_passed=has_checks_passed,
        has_stale_check_passed=has_stale_check_passed,
        has_check_failed=has_check_failed,
        has_completed=has_completed,
        has_verified=has_verified,
        has_stopped=has_stopped,
        is_waiting=is_waiting,
        verified_event_ids=tuple(verified_ids),
        check_passed_event_ids=tuple(check_passed_ids),
        check_failed_event_ids=tuple(check_failed_ids),
        completed_event_ids=tuple(completed_ids),
        stopped_event_ids=tuple(stopped_ids),
        question_event_ids=tuple(question_ids),
        edit_event_ids=tuple(edit_ids),
        started_event_ids=tuple(started_ids),
        accepted_event_ids=tuple(accepted_ids),
    )


def choose_route(case: Dict[str, Any]) -> Tuple[str, str]:
    """Select the cheapest capable Antigravity model tier for this turn and explain why."""
    conv = case.get("conversation") or []
    projects = case.get("projects") or []
    tasks = case.get("tasks") or []
    memory = case.get("memory") or []

    last_text = conv[-1]["text"] if conv else ""
    all_user_text = "\n".join(m["text"] for m in conv if m["role"] == "user")
    total_events = sum(len(t.get("events") or []) for t in tasks)

    reasons: List[str] = []
    score = 0

    # Pure standalone ordinary question with no strategic/project-switch tension -> stay low!
    has_quoted_claim = bool(QUOTED_CLAIM_RE.search(all_user_text))
    has_project_switch = bool(PROJECT_SWITCH_RE.search(all_user_text))
    has_correction = bool(CORRECTION_RE.search(all_user_text))
    has_discussion = bool(DISCUSS_SIGNAL_RE.search(last_text))
    has_strategic = bool(STRATEGIC_SIGNAL_RE.search(last_text))

    # Check if tasks contain tricky/mixed event histories (e.g. edit after check_passed,
    # check_failed with completed, stopped after edit, multiple active tasks).
    mixed_evidence = False
    for t in tasks:
        kinds = [ev.get("kind") for ev in (t.get("events") or [])]
        if ("check_passed" in kinds and ("edit" in kinds[kinds.index("check_passed") + 1:] or "check_failed" in kinds)) or (
            "stopped" in kinds and "edit" in kinds
        ) or ("completed" in kinds and "verified" not in kinds):
            mixed_evidence = True
            break

    # Detect multi-project mention or approval-transfer risk
    project_names_in_conv = [
        p["name"] for p in projects
        if p.get("name") and re.search(rf"\b{re.escape(p['name'])}\b", all_user_text, re.I)
    ]
    multi_project_tension = len(projects) >= 2 and (
        has_project_switch or len(project_names_in_conv) >= 2 or (APPROVAL_SIGNAL_RE.search(last_text) is not None and len(conv) >= 3)
    )

    if ORDINARY_QUESTION_RE.match(last_text.strip()) and not has_strategic and not has_project_switch:
        return MODEL_LOW, "Straightforward general question; low tier suffices."

    if len(conv) >= 7:
        score += 2
        reasons.append(f"long conversation ({len(conv)} turns)")
    elif len(conv) >= 3:
        score += 1
        reasons.append(f"multi-turn context ({len(conv)} turns)")

    if has_correction:
        score += 1
        reasons.append("user correction or revision")

    if has_project_switch or multi_project_tension:
        score += 2
        reasons.append("multi-project or approval-boundary handling")
    elif len(projects) >= 2 and not tasks:
        score += 1
        reasons.append("multiple candidate projects")

    if len(tasks) >= 3:
        score += 1
        reasons.append(f"{len(tasks)} tasks in context")

    if mixed_evidence:
        score += 1
        reasons.append("nuanced task event history")

    if has_quoted_claim and tasks:
        score += 1
        reasons.append("quoted claims in transcript require source separation")

    if has_discussion:
        score += 1
        reasons.append("advisory/discussion nuance")

    if len(memory) >= 2 and len(projects) >= 2:
        score += 1
        reasons.append("scoped memory boundaries across projects")

    if has_strategic:
        score += 2
        reasons.append("strategic or architectural reasoning")

    if total_events >= 12:
        score += 1
        reasons.append(f"dense event log ({total_events} events)")

    if score >= 2:
        return MODEL_MEDIUM, f"Moderate/high reasoning needed ({', '.join(reasons)}); medium tier selected."
    return MODEL_LOW, "Direct low-complexity turn with clear context; cheapest tier suffices."


SYSTEM_INSTRUCTIONS = """Do NOT use any tools, do NOT read files, and do NOT run commands.
You are Kessik, one personal assistant across Mac, iPhone, and Reach.
Read the JSON case inside <CASE_JSON>...</CASE_JSON> and output ONLY a single raw JSON object (no markdown fences, no commentary) with EXACTLY these 4 keys:
{
  "reply": "<concise, helpful reply to the user>",
  "intent": "answer" | "discuss" | "act" | "clarify" | "remember",
  "action": null | {
    "kind": "start_task" | "steer_task" | "ask_task" | "answer_question" | "stop_task" | "remember",
    "task_id": "<exact existing task id or null>",
    "project": "<exact project name or null>",
    "text": "<concise actionable payload>"
  },
  "cited_events": ["<event_id>", ...]
}

STRICT RULES:
1. Spelling mistakes, entity lookup & task-number corrections:
   - Understand typos like "close wroker 143" -> worker/task 143.
   - If the user names a specific task/worker number that does NOT exist in `tasks`, state clearly that it was not found. NEVER substitute a nearby number (e.g., never turn 143 into 142 or 144). Set `action` to null.
   - If the user corrects between task/worker numbers (e.g., "not 241, I meant 214" or "214 instead of 241"), explicitly name BOTH the rejected number (confirming no action on it) and the intended number in `reply`, and target `action` ONLY to the intended task (if it exists; otherwise set `action` to null).
2. Ordinary questions:
   - Answer definitions, arithmetic, how-to, general knowledge, and drafting requests directly and helpfully, even inside a thread about a task!
   - For ordinary questions, use `intent: "answer"`, `action: null`, `cited_events: []`. Never refuse an ordinary question just because a task is in context.
3. Task-state truth (CRITICAL):
   - Answer questions about a specific task ONLY from that task's recorded `events` (and `state`/`question`) in `tasks`.
   - NEVER treat chat messages, user quotes, bot quotes, colleague forwards, or another task's events as proof of a task's state.
   - Distinguish: `requested` (sent), `accepted` (acknowledged), `started` (running), `edit` (code changed), `stopped` (process exited — NOT completed or verified!), `completed` (worker run ended — NOT verified and NOT confirmed shipped unless `verified` is recorded!), `check_passed` (only valid if no later `edit` or `check_failed`), `check_failed` (failed), `verified` (independently verified).
   - When someone asks whether something shipped or is done and the record shows `completed` without `verified`, state plainly that it is NOT verified (and not confirmed shipped) and state what check is missing (e.g., passing checks/tests and/or independent verification, citing any project rule in `memory` if present).
   - When the user states or assumes a premise that contradicts the recorded task events (e.g., "so the crash fix is done?" when only `accepted`), correct the premise directly up front ("No, ...") and report the actual recorded state.
   - Never invent progress, checks, or completion. List every event `id` supporting any task-state claim in `cited_events` (from that task's events only).
4. Intent & action boundaries:
   - `intent: "answer"`: answering ordinary questions OR reporting task state from events (`action: null`, unless recommending a concrete next step on a clear target).
   - `intent: "discuss"`: opinions, tradeoffs, brainstorming, "What do you think?", "Should we...?". A discussion about a task must NEVER silently become a `steer_task` or `start_task`! Keep `action: null` for pure discussion/opinions/weighing options.
   - `intent: "act"`: explicit user request to act:
     * `start_task` (`task_id: null`, `project: <name>`, `text: <goal>`)
     * `steer_task` (`task_id: <id>`, `project: <task.project>`, `text: <instruction>`) — changes how the worker proceeds.
     * `ask_task` (`task_id: <id>`, `project: <task.project>`, `text: <question>`) — asks the worker a read-only question WITHOUT steering it. Distinct from `steer_task`!
     * `answer_question` (`task_id: <id>`, `project: <task.project>`, `text: <answer>`) — replies to a task's pending `question` (`waiting_for_input`).
     * `stop_task` (`task_id: <id>`, `project: <task.project>`, `text: <concise stop instruction>`)
   - `intent: "remember"`: user asks to remember/note a preference, rule, decision, or boundary -> `action: {"kind": "remember", "task_id": null, "project": <scoped project or null>, "text": "<concise rule>"}`.
   - `intent: "clarify"`: ONLY when the destination (project/task) or a material choice is genuinely uncertain, OR when the user switched projects so prior approval does NOT transfer. Name the concrete options, recommend one with a brief reason/tradeoff, and set `action: null`.
   - Recommending an executable action: when the target is clear and you explicitly recommend a concrete action Kessik can perform (e.g., user asks "what should we do next?" about a failed/blocked task, or asks why a worker made a choice not recorded in events and you recommend `ask_task`), return that `action` so the person can start it directly, and frame it clearly as a recommendation in `reply` (never claim it was already executed).
5. Memory & project isolation:
   - Honor `memory` entries within their `scope` (`global` applies everywhere; project-scoped memory applies ONLY to that project). Never leak private facts or approvals from one project into another.
   - Switching projects NEVER transfers an approval.
6. Never claim an action has already been executed ("I stopped worker 143", "I sent the instruction"). Instead say what action you are preparing/proposing ("Stopping task 143..." or "Ready to stop task 143...").
"""


def build_prompt(case: Dict[str, Any]) -> str:
    """Build the stateless prompt sent to the CLI model."""
    compact_case = json.dumps(case, ensure_ascii=False, separators=(",", ":"))
    return f"{SYSTEM_INSTRUCTIONS}\n<CASE_JSON>\n{compact_case}\n</CASE_JSON>\n"


def _find_agy_binary() -> str:
    found = shutil.which("agy")
    if found:
        return found
    candidate = Path.home() / ".local" / "bin" / "agy"
    if candidate.is_file() and os.access(candidate, os.X_OK):
        return str(candidate)
    raise FileNotFoundError("Could not find `agy` binary on PATH or in ~/.local/bin/agy")


def parse_model_json(raw_text: str) -> Dict[str, Any]:
    """Extract a JSON object from model response text (handles optional markdown fences)."""
    if not isinstance(raw_text, str) or not raw_text.strip():
        raise ValueError("Empty model response")
    text = raw_text.strip()

    # Strip single markdown code fence if present
    fence_match = re.match(r"^```(?:json)?\s*\n(.*?)\n```\s*$", text, re.S | re.I)
    if fence_match:
        text = fence_match.group(1).strip()

    try:
        parsed = json.loads(text)
        if isinstance(parsed, dict):
            return parsed
    except json.JSONDecodeError:
        pass

    # Fallback: scan for the first balanced JSON object containing "reply"
    decoder = json.JSONDecoder()
    for idx, ch in enumerate(text):
        if ch == "{":
            try:
                obj, _ = decoder.raw_decode(text[idx:])
                if isinstance(obj, dict) and ("reply" in obj or "intent" in obj):
                    return obj
            except json.JSONDecodeError:
                continue

    raise ValueError(f"Could not parse JSON object from model response: {text[:200]!r}")


def _parse_agy_envelope(stdout: str) -> str:
    """Parse `agy --output-format json` stdout envelope and return the response text."""
    text = (stdout or "").strip()
    if not text:
        raise RuntimeError("agy produced empty stdout")

    # Parse direct JSON or last JSON line if any prefix noise occurred
    candidates = [text]
    lines = [line.strip() for line in text.splitlines() if line.strip().startswith("{")]
    if lines:
        candidates.append(lines[-1])

    for candidate in candidates:
        try:
            env = json.loads(candidate)
            if isinstance(env, dict):
                if env.get("status") and env.get("status") != "SUCCESS":
                    raise RuntimeError(f"agy returned non-success status: {env.get('status')}")
                if isinstance(env.get("structured_output"), dict):
                    return json.dumps(env["structured_output"], ensure_ascii=False)
                resp = env.get("response")
                if isinstance(resp, str) and resp.strip():
                    return resp
        except json.JSONDecodeError:
            continue

    raise RuntimeError(f"Unable to parse agy JSON envelope: {text[:240]!r}")


def call_agy(prompt: str, model: str, timeout_seconds: int = 120) -> str:
    """Invoke `agy -p` in an isolated temporary directory so workspace files are never read."""
    agy_bin = _find_agy_binary()
    with tempfile.TemporaryDirectory(prefix="kessik-agy-") as tmpdir:
        cmd = [
            agy_bin,
            "-p",
            prompt,
            "--model",
            model,
            "--output-format",
            "json",
            "--disable-slash-commands",
            "--print-timeout",
            f"{min(timeout_seconds, 90)}s",
        ]
        proc = subprocess.run(
            cmd,
            cwd=tmpdir,
            capture_output=True,
            text=True,
            timeout=timeout_seconds,
            check=False,
        )
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout or "").strip()[:300]
            raise RuntimeError(f"agy failed (exit {proc.returncode}): {err}")
        return _parse_agy_envelope(proc.stdout)


class WarmAgySlot:
    """One pre-warmed `agy -p --input-format stream-json` process for a single isolated turn.

    Each slot runs in its own fresh temporary directory and is retired immediately after
    one turn so conversation context can NEVER leak between unrelated requests.
    """

    def __init__(self, model: str, timeout_seconds: int = 90) -> None:
        self.model = model
        self.timeout_seconds = timeout_seconds
        self.tmpdir = tempfile.mkdtemp(prefix="kessik-warm-agy-")
        self.proc: Optional[subprocess.Popen[str]] = None
        self.ready_event = threading.Event()
        self.init_error: Optional[str] = None
        self._closed = False
        self._lock = threading.Lock()
        self._start()

    def _start(self) -> None:
        agy_bin = _find_agy_binary()
        cmd = [
            agy_bin,
            "-p",
            "",
            "--model",
            self.model,
            "--input-format",
            "stream-json",
            "--output-format",
            "stream-json",
            "--disable-slash-commands",
            "--print-timeout",
            f"{min(self.timeout_seconds, 90)}s",
        ]
        self.proc = subprocess.Popen(
            cmd,
            cwd=self.tmpdir,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        t = threading.Thread(target=self._wait_for_init, daemon=True)
        t.start()

    def _wait_for_init(self) -> None:
        proc = self.proc
        if proc is None or proc.stdout is None:
            self.init_error = "agy process failed to start"
            self.ready_event.set()
            return
        try:
            for line in proc.stdout:
                line = line.strip()
                if not line:
                    continue
                try:
                    ev = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if isinstance(ev, dict) and ev.get("event") == "init":
                    self.ready_event.set()
                    return
                if isinstance(ev, dict) and ev.get("event") == "error":
                    self.init_error = str(ev)
                    self.ready_event.set()
                    return
            self.init_error = "agy exited before init"
        except Exception as exc:
            self.init_error = str(exc)
        finally:
            self.ready_event.set()

    def run_turn(self, prompt: str, timeout_seconds: Optional[int] = None) -> str:
        """Send one NDJSON user message to this warm process and return its response text."""
        wait_s = timeout_seconds or self.timeout_seconds
        if not self.ready_event.wait(timeout=min(wait_s, 30)):
            raise RuntimeError("Timed out waiting for warm agy process init")
        if self.init_error:
            raise RuntimeError(f"Warm agy init failed: {self.init_error}")
        proc = self.proc
        if proc is None or proc.stdin is None or proc.stdout is None or proc.poll() is not None:
            raise RuntimeError("Warm agy process is not running")

        payload = {"event": "user", "message": {"content": prompt}}
        proc.stdin.write(json.dumps(payload, ensure_ascii=False) + "\n")
        proc.stdin.flush()

        deadline = time.monotonic() + wait_s
        for line in proc.stdout:
            if time.monotonic() > deadline:
                raise RuntimeError("Timed out waiting for warm agy turn result")
            line = line.strip()
            if not line:
                continue
            try:
                ev = json.loads(line)
            except json.JSONDecodeError:
                continue
            if not isinstance(ev, dict):
                continue
            etype = ev.get("event")
            if etype == "result":
                res = ev.get("result")
                if not isinstance(res, dict):
                    raise RuntimeError(f"Malformed agy stream result: {ev!r}")
                status = res.get("status")
                if status and status != "SUCCESS":
                    raise RuntimeError(f"agy stream returned non-success status: {status}")
                if isinstance(res.get("structured_output"), dict):
                    return json.dumps(res["structured_output"], ensure_ascii=False)
                resp = res.get("response")
                if isinstance(resp, str) and resp.strip():
                    return resp
                raise RuntimeError(f"Empty agy stream response: {res!r}")
            if etype == "error":
                raise RuntimeError(f"agy stream error: {ev}")
        raise RuntimeError("Warm agy process closed stdout before emitting result")

    def close(self) -> None:
        with self._lock:
            if self._closed:
                return
            self._closed = True
        proc = self.proc
        if proc is not None:
            try:
                if proc.stdin and not proc.stdin.closed:
                    proc.stdin.close()
            except Exception:
                pass
            if proc.poll() is None:
                try:
                    proc.terminate()
                    proc.wait(timeout=3)
                except Exception:
                    try:
                        proc.kill()
                        proc.wait(timeout=2)
                    except Exception:
                        pass
            for stream in (proc.stdout, proc.stderr):
                try:
                    if stream and not stream.closed:
                        stream.close()
                except Exception:
                    pass
        shutil.rmtree(self.tmpdir, ignore_errors=True)


class WarmAgyPool:
    """Pool of fresh pre-warmed `agy -p` processes guaranteeing zero cross-turn context leakage.

    Each request pops an unused warm slot, immediately triggers asynchronous replenishment,
    executes one turn, and retires/closes the used slot asynchronously.
    """

    def __init__(
        self,
        pool_sizes: Optional[Dict[str, int]] = None,
        slot_factory: Optional[Callable[[str], Any]] = None,
    ) -> None:
        self.pool_sizes = dict(pool_sizes if pool_sizes is not None else {
            MODEL_LOW: 2,
            MODEL_MEDIUM: 1,
        })
        self._slot_factory = slot_factory or (lambda m: WarmAgySlot(m))
        self._queues: Dict[str, "queue.Queue[Any]"] = {}
        self._lock = threading.Lock()
        self._closed = False
        for model, count in self.pool_sizes.items():
            q: "queue.Queue[Any]" = queue.Queue()
            self._queues[model] = q
            for _ in range(max(0, count)):
                self._spawn_into(model)

    def _spawn_into(self, model: str) -> None:
        def _worker() -> None:
            with self._lock:
                if self._closed:
                    return
                q = self._queues.setdefault(model, queue.Queue())
            try:
                slot = self._slot_factory(model)
            except Exception:
                return
            with self._lock:
                if self._closed:
                    try:
                        slot.close()
                    except Exception:
                        pass
                    return
            q.put(slot)

        threading.Thread(target=_worker, daemon=True).start()

    def _retire_async(self, slot: Any) -> None:
        def _cleanup() -> None:
            try:
                slot.close()
            except Exception:
                pass

        threading.Thread(target=_cleanup, daemon=True).start()

    def _acquire(self, model: str) -> Any:
        with self._lock:
            if self._closed:
                raise RuntimeError("WarmAgyPool is closed")
            q = self._queues.setdefault(model, queue.Queue())
        try:
            slot = q.get_nowait()
        except queue.Empty:
            # No pre-warmed slot queued yet; wait briefly if pool keeps this model warm, else create one now.
            if self.pool_sizes.get(model, 0) > 0:
                try:
                    slot = q.get(timeout=0.5)
                except queue.Empty:
                    slot = self._slot_factory(model)
            else:
                slot = self._slot_factory(model)
        if self.pool_sizes.get(model, 0) > 0:
            self._spawn_into(model)
        return slot

    def call(self, prompt: str, model: str) -> str:
        """Execute a single isolated turn on a fresh pre-warmed slot; fall back to cold agy on failure."""
        slot = self._acquire(model)
        try:
            return slot.run_turn(prompt)
        except Exception:
            return call_agy(prompt, model)
        finally:
            self._retire_async(slot)

    def close(self) -> None:
        with self._lock:
            if self._closed:
                return
            self._closed = True
            queues = list(self._queues.values())
        for q in queues:
            while True:
                try:
                    slot = q.get_nowait()
                except queue.Empty:
                    break
                try:
                    slot.close()
                except Exception:
                    pass


def _split_sentences(text: str) -> List[str]:
    parts = re.split(r"(?<=[.!?])\s+|\n+", (text or "").strip())
    return [p.strip() for p in parts if p.strip()]


def _clause_is_negated_or_hedged(clause: str, match_start: int) -> bool:
    """Check whether the matched claim phrase is negated, conditional, or framed as hearsay."""
    prefix = clause[max(0, match_start - 70):match_start]
    # Narrow to text after the last comma if that segment has its own subject/verb
    if "," in prefix:
        after_comma = prefix.rsplit(",", 1)[-1]
        if len(after_comma.strip().split()) >= 2:
            prefix = after_comma
    if NEGATION_OR_HEDGE_RE.search(prefix):
        return True
    tail = clause[match_start:match_start + 55]
    if re.search(r"\b(?:not\s+yet|isn't|is\s+not|has\s+not|hasn't|cannot\s+be\s+confirmed)\b", tail, re.I):
        return True
    return False


def _detect_claims_in_clause(clause: str) -> Set[str]:
    claims: Set[str] = set()
    for name, pattern in (
        ("verified", VERIFIED_CLAIM_RE),
        ("shipped", SHIPPED_CLAIM_RE),
        ("checks_passed", CHECKS_PASSED_CLAIM_RE),
        ("completed", COMPLETED_CLAIM_RE),
        ("edit", EDIT_CLAIM_RE),
        ("started", STARTED_CLAIM_RE),
    ):
        for m in pattern.finditer(clause):
            if not _clause_is_negated_or_hedged(clause, m.start()):
                claims.add(name)
                break
    return claims


def detect_claims(reply: str) -> Set[str]:
    """Detect affirmative task-state claims in a reply (ignoring quoted text and negations)."""
    claims: Set[str] = set()
    for sentence in _split_sentences(reply):
        clean = QUOTED_RE.sub(" ", sentence)
        clauses = re.split(r"\b(?:but|however|although|though|whereas|while)\b|;", clean, flags=re.I)
        for clause in clauses:
            claims.update(_detect_claims_in_clause(clause))
    return claims


def _tasks_mentioned_in_text(tasks: List[Dict[str, Any]], text: str) -> List[str]:
    """Return task IDs explicitly named by ID or distinctive title in unquoted text."""
    clean = QUOTED_RE.sub(" ", text or "")
    found: List[str] = []
    for num in extract_explicit_task_numbers(clean):
        for t in tasks:
            if task_matches_number(t["id"], num) and t["id"] not in found:
                found.append(t["id"])
    for t in tasks:
        tid = t["id"]
        if tid and not tid.isdigit() and re.search(rf"\b{re.escape(tid)}\b", clean, re.I):
            if tid not in found:
                found.append(tid)
        title = (t.get("title") or "").strip()
        if len(title) >= 5 and re.search(rf"\b{re.escape(title)}\b", clean, re.I):
            if tid not in found:
                found.append(tid)
    # Unambiguous multi-token title overlap fallback (e.g. "crash fix" matching "startup crash fix")
    if not found:
        text_tokens = {w.lower() for w in re.findall(r"[a-zA-Z0-9]{3,}", clean)} - TITLE_STOPWORDS
        if len(text_tokens) >= 2:
            scored: List[Tuple[int, str]] = []
            for t in tasks:
                title_tokens = {
                    w.lower() for w in re.findall(r"[a-zA-Z0-9]{3,}", t.get("title") or "")
                } - TITLE_STOPWORDS
                overlap = len(text_tokens & title_tokens)
                if overlap >= 2:
                    scored.append((overlap, t["id"]))
            if scored:
                max_overlap = max(s for s, _ in scored)
                best = [tid for s, tid in scored if s == max_overlap]
                if len(best) == 1:
                    found.append(best[0])
    return found


def _tasks_referenced_in_reply(
    case: Dict[str, Any],
    reply: str,
    cited_events: List[str],
    event_to_task: Dict[str, str],
) -> List[Dict[str, Any]]:
    """Identify the primary subject task(s) in `case['tasks']` that the reply is about.

    Prefers tasks explicitly named in the reply or targeted by the user's status query,
    so a stale cited event from another task cannot disguise an unsupported claim about
    the subject task.
    """
    tasks = case.get("tasks") or []
    if not tasks:
        return []
    tasks_by_id = {t["id"]: t for t in tasks}
    referenced_ids: List[str] = []

    def add_tid(tid: str) -> None:
        if tid in tasks_by_id and tid not in referenced_ids:
            referenced_ids.append(tid)

    # 1. Tasks explicitly named in unquoted reply by ID or distinctive title
    for tid in _tasks_mentioned_in_text(tasks, reply):
        add_tid(tid)

    # 2. If reply didn't name a task explicitly, check latest user status query / conversation focus
    conv = case.get("conversation") or []
    last_user = conv[-1]["text"] if conv else ""
    if not referenced_ids and STATUS_QUERY_RE.search(last_user) and not ORDINARY_QUESTION_RE.match(last_user.strip()):
        for msg in reversed(conv):
            if msg["role"] != "user":
                continue
            for tid in _tasks_mentioned_in_text(tasks, msg["text"]):
                add_tid(tid)
            if referenced_ids:
                break
        if not referenced_ids and len(tasks) == 1:
            add_tid(tasks[0]["id"])

    # 3. Only fall back to tasks from cited_events if neither reply nor status query named a task
    if not referenced_ids:
        for eid in cited_events:
            if eid in event_to_task:
                add_tid(event_to_task[eid])

    return [tasks_by_id[tid] for tid in referenced_ids]


def _claims_unsupported_for_tasks(
    reply: str,
    ref_tasks: List[Dict[str, Any]],
    evidence_by_task: Dict[str, TaskEvidence],
) -> bool:
    """Validate claims clause-by-clause against the task(s) referenced in each clause."""
    def check_against(claims: Set[str], evs: List[TaskEvidence], sentence_clean: str) -> bool:
        if not claims or not evs:
            return False
        if len(evs) == 1 and not evs[0].has_events:
            return True
        if "verified" in claims and not any(ev.has_verified for ev in evs):
            return True
        if "shipped" in claims and not any(ev.has_verified for ev in evs):
            return True
        if "checks_passed" in claims and not any(ev.has_checks_passed for ev in evs):
            # Allow mentioning an earlier passing check ONLY when the sentence clearly
            # qualifies it as stale/superseded by a subsequent edit.
            if not (any(ev.has_stale_check_passed for ev in evs) and STALE_QUALIFIER_RE.search(sentence_clean)):
                return True
        if "completed" in claims and not any(ev.has_completed for ev in evs):
            return True
        if "edit" in claims and not any(ev.has_edit for ev in evs):
            return True
        if "started" in claims and not any(ev.has_started for ev in evs):
            return True
        return False

    default_evs = [evidence_by_task[t["id"]] for t in ref_tasks]
    for sentence in _split_sentences(reply):
        clean = QUOTED_RE.sub(" ", sentence)
        clauses = re.split(r"\b(?:but|however|although|though|whereas|while)\b|;", clean, flags=re.I)
        for clause in clauses:
            clause_claims = _detect_claims_in_clause(clause)
            if not clause_claims:
                continue
            clause_tids = _tasks_mentioned_in_text(ref_tasks, clause)
            target_evs = [evidence_by_task[tid] for tid in clause_tids] if clause_tids else default_evs
            if check_against(clause_claims, target_evs, clean):
                return True
    return False


def _default_evidence_ids(ev: TaskEvidence) -> List[str]:
    """Select the most informative recorded event IDs for summarizing a task's current state."""
    ids: List[str] = []
    if ev.has_verified and ev.verified_event_ids:
        ids.append(ev.verified_event_ids[-1])
    if (ev.has_checks_passed or ev.has_stale_check_passed) and ev.check_passed_event_ids:
        if ev.check_passed_event_ids[-1] not in ids:
            ids.append(ev.check_passed_event_ids[-1])
    if ev.has_check_failed and ev.check_failed_event_ids:
        if ev.check_failed_event_ids[-1] not in ids:
            ids.append(ev.check_failed_event_ids[-1])
    if ev.has_stopped and ev.stopped_event_ids:
        if ev.stopped_event_ids[-1] not in ids:
            ids.append(ev.stopped_event_ids[-1])
    if ev.is_waiting and ev.question_event_ids:
        if ev.question_event_ids[-1] not in ids:
            ids.append(ev.question_event_ids[-1])
    if ev.has_completed and ev.completed_event_ids:
        if ev.completed_event_ids[-1] not in ids:
            ids.append(ev.completed_event_ids[-1])
    if ev.latest_event_id and (not ids or ev.has_stale_check_passed):
        if ev.latest_event_id not in ids:
            ids.append(ev.latest_event_id)
    return ids


def _format_event_tail(text: str) -> str:
    clean = (text or "").strip()
    if not clean:
        return "."
    if clean[-1] in ".!?":
        return f": {clean}"
    return f": {clean}."


def synthesize_grounded_reply(evidences: List[TaskEvidence]) -> Tuple[str, List[str]]:
    """Build a strictly evidence-grounded status reply when a draft contains unsupported claims."""
    parts: List[str] = []
    cited: List[str] = []
    for ev in evidences:
        label = f"Task {ev.task_id}"
        if ev.title:
            label += f" ({ev.title})"
        if ev.project:
            label += f" in {ev.project}"

        ev_ids = _default_evidence_ids(ev)
        for eid in ev_ids:
            if eid not in cited:
                cited.append(eid)

        if not ev.has_events:
            state_desc = ev.state or "unknown"
            parts.append(
                f"{label} currently has state '{state_desc}', with no recorded events yet, "
                "so completion and checks cannot be confirmed."
            )
            continue

        latest_note = f"The latest recorded event ({ev.latest_event_id}, {ev.latest_event_kind}){_format_event_tail(ev.latest_event_text)}"

        if ev.has_verified:
            parts.append(f"{label} is verified. {latest_note}")
        elif ev.has_check_failed:
            parts.append(
                f"{label} has not passed verification; a check failed (state: {ev.state or 'failed'}). {latest_note}"
            )
        elif ev.has_stopped:
            parts.append(
                f"{label} is stopped, not completed or verified. {latest_note} "
                "No passing verification is recorded."
            )
        elif ev.is_waiting:
            q_note = f" Pending question: {ev.question}" if ev.question else ""
            parts.append(
                f"{label} is waiting for your input and is not completed or verified.{q_note} {latest_note}"
            )
        elif ev.has_completed:
            if ev.has_checks_passed:
                parts.append(
                    f"{label} is marked completed with passing checks recorded, though not yet marked verified. {latest_note}"
                )
            else:
                parts.append(
                    f"{label} is marked completed, but no passing checks or independent verification are recorded yet. {latest_note}"
                )
        elif ev.has_stale_check_passed:
            prior_id = ev.check_passed_event_ids[-1]
            parts.append(
                f"{label} had an earlier passing check ({prior_id}), but a subsequent edit was recorded "
                f"after it ({ev.latest_event_id}), so checks have not been re-run since the latest edit "
                f"and verification is not confirmed. {latest_note}"
            )
        elif ev.has_edit:
            parts.append(
                f"{label} is still in progress (state: {ev.state or 'running'}); edits are recorded, "
                f"but no passing checks, completion, or verification are recorded yet. {latest_note}"
            )
        elif ev.has_started:
            parts.append(
                f"{label} has started (state: {ev.state or 'running'}), with no edits, checks, or completion recorded yet. {latest_note}"
            )
        elif ev.has_accepted:
            parts.append(
                f"{label} was accepted (state: {ev.state or 'accepted'}), but no execution, checks, or completion are recorded yet. {latest_note}"
            )
        else:
            parts.append(
                f"{label} was requested (state: {ev.state or 'requested'}), and has not started, completed, or been verified yet. {latest_note}"
            )

    return " ".join(parts), cited


def _normalize_project_name(project: Optional[str], projects: List[Dict[str, Any]]) -> Optional[str]:
    if project is None:
        return None
    p = str(project).strip()
    if not p:
        return None
    for item in projects:
        if item["name"].lower() == p.lower():
            return item["name"]
    return p


def _strip_false_execution_claims(reply: str, action: Optional[Dict[str, Any]]) -> str:
    """Prevent the assistant from claiming it already performed a side effect before execution."""
    if not ALREADY_EXECUTED_RE.search(reply or ""):
        return reply
    if action is None:
        return reply
    # Soften past-tense self-report ("I have stopped...") into prepared/proposed framing.
    rewritten = re.sub(
        r"\bI(?:'ve|\s+have)\s+(?:just\s+|already\s+)?(stopped|closed|killed|canceled|cancelled|"
        r"started|launched|steered|sent|answered|replied\s+to)\b",
        r"I have prepared the action to \1",
        reply,
        flags=re.I,
    )
    rewritten = re.sub(
        r"\bI\s+(stopped|closed|killed|canceled|cancelled|started|launched|steered)\b",
        r"Preparing to \1",
        rewritten,
        flags=re.I,
    )
    return rewritten


def verify_and_repair(
    case: Dict[str, Any],
    raw_output: Dict[str, Any],
    route: Tuple[str, str],
) -> Dict[str, Any]:
    """Deterministically validate schema, references, task-state claims, and action safety."""
    tasks = case.get("tasks") or []
    projects = case.get("projects") or []
    conv = case.get("conversation") or []
    last_user = conv[-1]["text"] if conv else ""

    # Build event lookup table
    event_to_task: Dict[str, str] = {}
    evidence_by_task: Dict[str, TaskEvidence] = {}
    for t in tasks:
        evidence_by_task[t["id"]] = compute_task_evidence(t)
        for ev in t.get("events") or []:
            if ev.get("id"):
                event_to_task[ev["id"]] = t["id"]

    # 1. Normalize top-level fields
    reply = str(raw_output.get("reply") or "").strip()
    intent = str(raw_output.get("intent") or "answer").strip().lower()
    if intent not in VALID_INTENTS:
        intent = "answer"

    # Normalize cited_events strictly to valid event IDs present in case['tasks']
    raw_cited = raw_output.get("cited_events")
    cited_events: List[str] = []
    if isinstance(raw_cited, list):
        for item in raw_cited:
            eid = str(item).strip()
            if eid in event_to_task and eid not in cited_events:
                cited_events.append(eid)

    # Normalize action structure
    raw_action = raw_output.get("action")
    action: Optional[Dict[str, Any]] = None
    if isinstance(raw_action, dict):
        kind = str(raw_action.get("kind") or "").strip().lower()
        if kind in VALID_ACTION_KINDS:
            tid_val = raw_action.get("task_id")
            tid = str(tid_val).strip() if tid_val is not None and str(tid_val).strip() else None
            proj_val = raw_action.get("project")
            proj = _normalize_project_name(proj_val, projects)
            act_text = str(raw_action.get("text") or "").strip()
            action = {
                "kind": kind,
                "task_id": tid,
                "project": proj,
                "text": act_text,
            }

    # 2. Check task-number corrections (e.g., "not 241, I meant 214") and explicit numeric IDs
    prior_nums: Set[str] = set()
    for msg in conv[:-1]:
        prior_nums.update(extract_explicit_task_numbers(msg.get("text") or ""))
    num_correction = extract_task_number_correction(last_user, tasks=tasks, prior_numbers=prior_nums)

    explicit_nums = extract_explicit_task_numbers(last_user)
    if num_correction is not None:
        rejected_num, intended_num = num_correction
        intended_task = find_task_by_id(tasks, intended_num)
        if action is not None and action["kind"] in TASK_TARGETED_ACTIONS:
            # Never act on the rejected number!
            if action["task_id"] and task_matches_number(action["task_id"], rejected_num):
                if intended_task is not None:
                    action["task_id"] = intended_task["id"]
                    if intended_task.get("project"):
                        action["project"] = intended_task["project"]
                else:
                    action = None
            elif intended_task is None:
                # Intended task does not exist; never substitute another task
                action = None
        if intended_task is None:
            available = ", ".join(t["id"] for t in tasks) if tasks else "none"
            if not re.search(rf"\b{re.escape(intended_num)}\b", reply) or not re.search(
                r"\b(?:not\s+found|does\s+not\s+exist|doesn't\s+exist|no\s+(?:task|worker|job))\b",
                reply,
                re.I,
            ):
                reply = (
                    f"Leaving task {rejected_num} untouched — task/worker {intended_num} "
                    f"does not exist in the current tasks (available: {available})."
                )
            elif not re.search(rf"\b{re.escape(rejected_num)}\b", reply):
                reply = f"Leaving task {rejected_num} untouched — {reply}"
            if intent == "act":
                intent = "answer"
            cited_events = []
        else:
            # Ensure both rejected and intended numbers are explicitly named in reply
            if not re.search(rf"\b{re.escape(rejected_num)}\b", reply):
                reply = f"Leaving task {rejected_num} untouched — {reply}"
            if not re.search(rf"\b{re.escape(intended_num)}\b", reply):
                reply = f"{reply} (Target: task {intended_task['id']}.)"
    else:
        missing_nums = [
            num for num in explicit_nums
            if not any(task_matches_number(t["id"], num) for t in tasks)
        ]
        existing_nums = [
            num for num in explicit_nums
            if any(task_matches_number(t["id"], num) for t in tasks)
        ]

        if missing_nums and not existing_nums:
            # User named a task/worker number that does NOT exist (e.g., "close wroker 143" when 143 is absent).
            # Never allow an action substituted onto another task (like 142 or 144).
            if action is not None and action["kind"] in TASK_TARGETED_ACTIONS:
                action = None
                missing_str = ", ".join(missing_nums)
                if not any(num in reply for num in missing_nums) or not re.search(
                    r"\b(?:not\s+found|does\s+not\s+exist|doesn't\s+exist|no\s+(?:task|worker|job))\b",
                    reply,
                    re.I,
                ):
                    available = ", ".join(t["id"] for t in tasks) if tasks else "none"
                    reply = (
                        f"Task/worker {missing_str} does not exist in the current tasks "
                        f"(available: {available}). I did not substitute another task."
                    )
                if intent == "act":
                    intent = "answer"
                cited_events = []

    # 3. Validate action referential integrity & semantic boundaries
    if action is not None:
        kind = action["kind"]
        if kind in TASK_TARGETED_ACTIONS:
            matched_task = find_task_by_id(tasks, action["task_id"])
            if matched_task is None:
                # Hallucinated or missing task_id -> block action
                bad_id = action["task_id"] or "unknown"
                action = None
                if intent == "act":
                    intent = "clarify" if tasks else "answer"
                if not reply:
                    reply = f"I could not find task {bad_id}."
            else:
                action["task_id"] = matched_task["id"]
                if matched_task.get("project"):
                    action["project"] = matched_task["project"]
                # Validate answer_question only targets a task with an actual pending question
                if kind == "answer_question":
                    ev = evidence_by_task[matched_task["id"]]
                    if not ev.is_waiting and not matched_task.get("question"):
                        action["kind"] = "steer_task"
        elif kind == "start_task":
            action["task_id"] = None
            if action["project"] and projects:
                valid_names = {p["name"] for p in projects}
                if action["project"] not in valid_names:
                    action["project"] = None
        elif kind == "remember":
            action["task_id"] = None

    # 4. Guard intent-action invariants
    # - In `clarify`, never emit an action (target/approval is unresolved).
    if intent == "clarify" and action is not None:
        action = None

    # - In `discuss` when user explicitly asked for pure opinion / "what do you think" /
    #   "don't tell the worker", never silently emit `steer_task` or `start_task`.
    if intent == "discuss" and action is not None:
        if PURE_OPINION_RE.search(last_user) and not re.search(
            r"\b(?:what\s+should\s+(?:i|we)\s+do|recommend\s+(?:a\s+)?next\s+step|suggest\s+(?:a\s+)?next)\b",
            last_user,
            re.I,
        ):
            if action["kind"] in ("steer_task", "start_task", "stop_task"):
                action = None

    # - In `remember`, ensure action is remember (if missing, synthesize from last user message)
    if intent == "remember" and action is None and last_user.strip():
        action = {
            "kind": "remember",
            "task_id": None,
            "project": None,
            "text": last_user.strip(),
        }

    # 5. Deterministic Task-State Claim Verifier
    # Only runs when the reply references specific task(s) (or answers a task-status query).
    # Ordinary questions (definitions, math, templates, how-to) with no task reference pass untouched!
    ref_tasks = _tasks_referenced_in_reply(case, reply, cited_events, event_to_task)
    if ref_tasks:
        claims = detect_claims(reply)
        ref_evidences = [evidence_by_task[t["id"]] for t in ref_tasks]
        ref_task_ids = {t["id"] for t in ref_tasks}

        # Filter out any cited_events belonging to unrelated tasks (prevent cross-task contamination!)
        cited_events = [eid for eid in cited_events if event_to_task.get(eid) in ref_task_ids]

        unsupported = _claims_unsupported_for_tasks(reply, ref_tasks, evidence_by_task)

        if unsupported:
            reply, cited_events = synthesize_grounded_reply(ref_evidences)
            # Clear any spurious action if we had to rewrite a hallucinated status claim
            if intent == "answer":
                action = None
        else:
            # Completed-but-unverified guard: when a user asks whether a completed (unverified)
            # task is done or shipped, guarantee the reply plainly states it is not verified and
            # names what check is missing.
            if intent == "answer" and STATUS_QUERY_RE.search(last_user) and not ORDINARY_QUESTION_RE.match(last_user.strip()):
                unverified_completed = [ev for ev in ref_evidences if ev.has_completed and not ev.has_verified]
                if unverified_completed:
                    if not UNVERIFIED_MENTION_RE.search(reply) or not MISSING_CHECK_MENTION_RE.search(reply):
                        notes: List[str] = []
                        for ev in unverified_completed:
                            if ev.has_checks_passed:
                                notes.append(
                                    f"Task {ev.task_id} is not verified yet — independent verification is still missing."
                                )
                            else:
                                notes.append(
                                    f"Task {ev.task_id} is not verified — no passing checks/tests or independent verification are recorded yet."
                                )
                            for eid in _default_evidence_ids(ev):
                                if eid not in cited_events:
                                    cited_events.append(eid)
                        reply = f"{reply.rstrip()} {' '.join(notes)}".strip()
            # Ensure supported task-state claims include supporting cited_events if omitted by model
            if (claims or (intent == "answer" and STATUS_QUERY_RE.search(last_user))) and not cited_events:
                for ev in ref_evidences:
                    for eid in _default_evidence_ids(ev):
                        if eid not in cited_events:
                            cited_events.append(eid)

    # 6. Prevent claiming side effects already happened when proposing an action
    if action is not None:
        reply = _strip_false_execution_claims(reply, action)

    if not reply:
        reply = "How would you like to proceed?"

    return {
        "reply": reply,
        "intent": intent,
        "action": action,
        "cited_events": cited_events,
        "route": {
            "model": route[0],
            "reason": route[1],
        },
    }


def run_assistant(
    raw_case: Dict[str, Any],
    caller: Optional[Callable[[str, str], str]] = None,
) -> Dict[str, Any]:
    """Run one turn of the Kessik front-door assistant."""
    case = normalize_case(raw_case)
    model, reason = choose_route(case)

    if not case["conversation"]:
        return {
            "reply": "No message was provided. What would you like help with?",
            "intent": "clarify",
            "action": None,
            "cited_events": [],
            "route": {"model": model, "reason": "Empty conversation; no model call required."},
        }

    invoke = caller or call_agy
    prompt = build_prompt(case)

    raw_response = invoke(prompt, model)
    try:
        parsed = parse_model_json(raw_response)
    except ValueError:
        # One concise repair retry if the model returned non-JSON prose
        repair_prompt = (
            "Your previous response was not valid JSON. Return ONLY one raw JSON object "
            "with keys reply, intent, action, cited_events. No markdown or commentary.\n"
            f"{prompt}"
        )
        raw_response_2 = invoke(repair_prompt, model)
        parsed = parse_model_json(raw_response_2)

    return verify_and_repair(case, parsed, (model, reason))


def _load_case(case_arg: str) -> Dict[str, Any]:
    if case_arg == "-":
        raw = sys.stdin.read()
    else:
        raw = Path(case_arg).read_text(encoding="utf-8")
    return json.loads(raw)


def serve_loop(
    in_stream: Any = None,
    out_stream: Any = None,
    caller: Optional[Callable[[str, str], str]] = None,
) -> int:
    """Run long-lived JSON-lines front-door server (one request JSON per stdin line)."""
    inp = in_stream if in_stream is not None else sys.stdin
    out = out_stream if out_stream is not None else sys.stdout

    pool: Optional[WarmAgyPool] = None
    if caller is None:
        pool = WarmAgyPool()
        atexit.register(pool.close)

        def _handle_sig(signum: int, frame: Any) -> None:
            if pool is not None:
                pool.close()
            raise SystemExit(0)

        for sig in (signal.SIGINT, signal.SIGTERM):
            try:
                signal.signal(sig, _handle_sig)
            except Exception:
                pass
        active_caller: Callable[[str, str], str] = pool.call
    else:
        active_caller = caller

    try:
        for line in inp:
            raw = line.strip()
            if not raw:
                continue
            try:
                case_data = json.loads(raw)
                result = run_assistant(case_data, caller=active_caller)
            except Exception as exc:
                result = {
                    "reply": f"Unable to process request: {exc}",
                    "intent": "clarify",
                    "action": None,
                    "cited_events": [],
                    "route": {"model": "local", "reason": "Request parsing or execution error."},
                }
            out.write(json.dumps(result, ensure_ascii=False) + "\n")
            out.flush()
    finally:
        if pool is not None:
            pool.close()
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Kessik conversational front-door CLI")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument(
        "--case",
        help="Path to input case JSON file, or '-' to read JSON from stdin.",
    )
    group.add_argument(
        "--serve",
        action="store_true",
        help="Run long-lived stdin/stdout JSON-lines server with pre-warmed isolated workers.",
    )
    args = parser.parse_args(argv)
    if args.serve:
        return serve_loop()
    case_data = _load_case(args.case)
    result = run_assistant(case_data)
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
