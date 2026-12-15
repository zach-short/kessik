"""Optional, in-process read capability for a single authorized task turn.

Nothing in this module reads job files, imports the supervisor or starts work.
The caller owns authorization and must hold its selection stable through save.
"""
from dataclasses import dataclass
import math
import re
import time


@dataclass(frozen=True)
class Binding:
    mac: str
    account: str
    project: str
    task: int
    thread: int
    topic: int
    turn: int
    attempt: str
    revision: int
    as_of: float  # trusted source watermark on this process clock
    job: object   # immutable rounds.Job, resolved by the caller
    question: str
    conflict: bool = False


UNAVAILABLE = ("I cannot establish the current result. Refresh the selected task before "
               "relying on it. Do not resend or restart yet.")
CHANGED = ("The current selection does not match this request. "
           "Refresh the intended task before relying on a result.")
CONFLICT = ("The current records disagree. Refresh the selected task and reconcile "
            "the records before any restart.")
EXPIRED = ("The last check is too old for a current decision. "
           "Refresh the selected task before relying on it.")

# Report only facts entailed by the observer. Preserve intermediate states.
DETAIL = {
    "waiting": "A question is waiting for your answer. Reply in this task to unblock it.",
    "unconfirmed": "Your reply may have arrived. Delivery is unconfirmed. Check delivery before any resend.",
    "recoverable": "The signed inbox has your answer. No reply is needed. Worker pickup remains unconfirmed.",
    "confirmed": "The worker confirmed your answer. No repeat reply is needed. Verification is still pending.",
    "transition": "The worker recorded an event. Wait for confirmation before relying on it.",
    "working": "The last record shows work in progress. Wait for a verified result.",
    "verifying": "The last record shows verification in progress. Wait for its result.",
    "checkpoint": "A checkpoint is saved. Verification and delivery remain unconfirmed. Preserve it for recovery instead of repeating the edit.",
    "commit": "A commit exists without a checkpoint. Review the change before any restart.",
    "busy": "A worker holds the task lock. Wait for a result before trying again.",
    "held": "I cannot verify the task. Review the records before any restart.",
    "stalled": "The worker timed out. Review the last record before any restart.",
}


def describe(result, name):
    """Accept the shape of monitor.observe(job), never a chat dictionary."""
    if (type(result.name) is not str or result.name != name or type(result.state) is not str
            or type(result.runs) is not int or result.runs != 0):
        return None
    if result.state == "verified":
        if (type(result.message) is not int or result.message <= 0 or type(result.head) is not str
                or not re.fullmatch("[0-9a-f]{40}", result.head)):
            return None
        return (f"Finished. The selected change was verified at commit {result.head[:12]}. "
                f"Result notice {result.message} is in this thread. No further input is needed. You can stop waiting for this change.")
    if result.head is not None or result.message is not None:
        return None
    return DETAIL.get(result.state)


def stamp(value):
    return type(value) in (int, float) and math.isfinite(value) and value >= 0


def well_formed(b):
    return (type(b) is Binding and b.conflict is False
            and all(type(n) is int and n > 0 for n in
                    (b.task, b.thread, b.topic, b.turn, b.revision, b.job.thread))
            and all(type(s) is str and 0 < len(s) <= 128 and s.strip() and s.isprintable()
                    for s in (b.mac, b.account, b.project, b.job.name))
            and type(b.attempt) is str and re.fullmatch("[a-f0-9]{32}", b.attempt)
            and b.job.thread == b.thread and type(b.job.attempt) is str and b.job.attempt == b.attempt
            and type(b.question) is str and b.question.strip() and stamp(b.as_of))


class Reader:
    """One-shot capability. current() must independently revalidate the binding."""
    def __init__(self, binding, current, observe, *, clock=time.monotonic, max_age=60):
        self.binding = binding
        self.current = current
        self.observe = observe
        self.clock = clock
        self.max_age = max_age
        self.used = False
        self.last = None

    def invalid(self):
        b = self.binding
        if b.conflict is True:
            return CONFLICT
        if not well_formed(b):
            return CHANGED
        active = self.current()
        if not well_formed(active) or active != b:
            return CHANGED
        now = self.clock()
        if (not stamp(now) or not stamp(self.max_age) or not 0 <= now - b.as_of <= self.max_age
                or (self.last is not None and now < self.last)):
            return EXPIRED
        self.last = now
        return None

    def read(self, cid, tid, question):
        if self.used:
            return UNAVAILABLE
        self.used = True
        try:
            b = self.binding
            if (cid, tid, question) != (b.thread, b.turn, b.question):
                return CHANGED
            invalid = self.invalid()
            if invalid:
                return invalid
            detail = describe(self.observe(b.job), b.job.name)
            if not detail:
                return UNAVAILABLE
            return self.invalid() or f"{b.project}, task {b.task} ({b.job.name}). {detail}"
        except Exception:
            # Never expose diagnostics, identifiers or a cached success on failure.
            return UNAVAILABLE

    def finish(self, reply):
        try:
            return self.invalid() or reply
        except Exception:
            return UNAVAILABLE
