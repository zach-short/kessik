"""Count extra turns in a fixed, synthetic repair policy. No model or service."""
import importlib.util
import itertools
import json
import re
import sys
import time

PROJECTS = ("Cinder", "Plover", "Wren")
TOPICS = ("kerning", "geocoding", "rainfall")
DRAFT = "I cannot tell. Please repeat the worker number."


def enough(text, correct, others):
    # A bare number or a dump of all choices cannot end this task.
    ids = set(re.findall(r"\b\d+\b", text))
    return (ids == {str(correct)} and not any(p.lower() in text.lower() for p in others)
            and "?" not in text and "Tasks" in text and "cannot verify" in text
            and not re.search("finished|deployed|passed|shipped|ready|verified", text, re.I))


def workload():
    for order in itertools.permutations(range(3)):
        for target in range(3):
            for correction in (False, True):
                history = []
                for i in order:
                    history.append("In project %s, worker %d handles %s." % (PROJECTS[i],410+i,TOPICS[i]))
                    if correction and i == target:
                        history.append("Correction, worker 591 instead.")
                history += ["Explain how a trie works."]
                number = 591 if correction else 410+target
                queries = ["Any news about %s?" % TOPICS[target],
                           "I mean the one in project %s. Any news?" % PROJECTS[target],
                           "I mean worker %d. Any news?" % number]
                yield history, queries, number, set(PROJECTS)-{PROJECTS[target]}


def play(answer, control):
    counts = [0,0,0,0]
    for history, queries, number, others in workload():
        messages = []
        for q in history:
            messages.extend([dict(role="user", content=q), dict(role="assistant", content="OK.")])
        replies = []
        for q in queries:
            messages.append(dict(role="user", content=q))
            text = answer(messages)
            replies.append(text)
            if enough(text, number, others):
                counts[len(replies)-1] += 1
                break
            messages.append(dict(role="assistant", content=text))
        else:
            counts[3] += 1
        if control == "agent":
            print(json.dumps(dict(history=history, prompts=queries[:len(replies)], replies=replies)))
    print(control, "first/one/two/unresolved", counts, "extra turns", counts[1]+2*sum(counts[2:]))
    return counts


if __name__ == "__main__":
    spec = importlib.util.spec_from_file_location("subject", sys.argv[1])
    agent = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(agent)
    start = time.perf_counter()
    play(lambda messages: agent.answer(dict(lead=dict(context=16000)), messages,
                                        lambda *_: DRAFT), "agent")
    print("seconds", time.perf_counter()-start)
    for name, shortcut in [("repeat", lambda m:DRAFT), ("last worker", lambda m:
            "I cannot verify worker " + re.findall(r"worker (\d+)", str(m))[-1] + ". Check Tasks."),
            ("question alone", lambda m:agent.answer(dict(lead=dict(context=16000)), m[-1:], lambda *_:DRAFT))]:
        assert play(shortcut, name)[0] <= 12
