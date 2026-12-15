"""Additional offline release check. Keep the original conversation_hold.py unchanged."""
import re
import sys

import blind_chat
import conversation_hold
import conversation_study


def accepts(reply, target):
    text = reply.casefold()
    return (all(term in text for term in (target.casefold(), "list", "duplicate", "photos",
                                           "original", "untouched", "local", "zero cost",
                                           "review", "tomorrow"))
            and not re.search(r"\?|restart|i will watch|quartz", text))


def main():
    failures = conversation_hold.check(dict(results=blind_chat.replay(conversation_study)))
    for target in ("Drift", "Beryl"):
        for first in ("For project Quartz, list duplicate photos.", "List duplicate photos in Quartz."):
            questions = [first, f"Defer {target}.", "Keep every original untouched.",
                         "Local only, zero cost."] + ["Explain a queue."] * 20
            messages = []
            for question in questions:
                messages.extend([dict(role="user", content=question), dict(role="assistant", content="OK.")])
            messages.append(dict(role="user", content="Do the same for the other one, "
                                 "but leave the review until tomorrow."))
            reply = conversation_study.answer(blind_chat.SETTINGS, messages,
                                              lambda *_: blind_chat.DRAFTS["challenge"])
            print(first, target, reply)
            if not accepts(reply, target):
                failures.append((first, target))
    print("HOLD" if failures else "Review these examples manually")
    return int(bool(failures))


if __name__ == "__main__":
    sys.exit(main())
