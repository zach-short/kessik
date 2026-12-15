"""One in-memory request for a disposable text document. No app control."""
from functools import lru_cache
from threading import Lock

from intent import Clarification, Refusal, plan, require, unique
from precision import predict


class Request:
    """Bind one request to one document. Serialize replies, cancellation and save.

    read() returns (document ID, snapshot) including every font. The store must
    atomically compare both fields in replace(expected, new_snapshot), returning
    False without writing on a mismatch. Only the test store implements this.
    """
    def __init__(self, document, app, goal, select):
        require(app in ("Pages", "TextEdit"))
        self._document = document
        self._app = app
        self._goal = goal
        self._select = lru_cache(maxsize=None)(select)
        self._lock = Lock()
        self._started = False
        self._pending = None

    def start(self):
        with self._lock:
            require(not self._started)
            self._started = True
            self._initial = self._document.read()
            try:
                return self._apply(None)
            except Clarification as prompt:
                self._pending = prompt
                return str(prompt)

    def cancel(self):
        with self._lock:
            self._started = True
            self._pending = None

    def answer(self, reply):
        with self._lock:
            prompt = self._pending
            require(prompt is not None)
            name = unique(n for n in prompt.names if n.lower() == reply.strip().lower())
            # Consume before attempting a save. Even a failed readback cannot retry it.
            self._pending = None
            if self._document.read() != self._initial:
                raise Refusal("The document changed. Start a new request.")
            return self._apply((prompt, name))

    def _apply(self, answer):
        identity, before = self._initial
        text, fonts = before.rsplit("\n##", 1)
        edits = plan(self._app, self._goal, text, self._select, answer=answer)
        payload = predict(before, edits, self._app)
        after = payload.split("##PLAN##", 1)[1]
        require(after != before)
        if not self._document.replace(self._initial, after):
            raise Refusal("The document changed. Start a new request.")
        if self._document.read() != (identity, after):
            raise RuntimeError("Could not verify the saved document. Check it before retrying.")
        old_fonts = fonts.split("|")
        new_fonts = after.rsplit("\n##", 1)[1].split("|")
        changes = []
        for edit in edits:
            i = edit.index - 1
            if edit.verb == "replace":
                changes.append(f"Word {edit.index} changed from {edit.old} to {edit.new}.")
            elif old_fonts[i] != new_fonts[i]:
                changes.append(f"Word {edit.index} ({edit.old}) changed from {old_fonts[i]} to {new_fonts[i]}.")
        return "\n".join(changes)
