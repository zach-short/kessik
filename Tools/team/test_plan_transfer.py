"""Row 183: does a correct answer transfer to a conversation it was not built on?

Offline and scripted only. Every reply here comes from the study parser (or a
control) with a fixed script standing in for the model. Nothing here measures
real model ability, and no live inference is run. Projects are fictional.

Matched conversations differ in one fact, so a reply that merely repeats a
memorized phrase cannot track the change. Expected facts live in CASES.expect
and are never passed to the system under test: the only input is the user
turns plus the scripted draft (checked by test_inputs_hide_the_expected_answers).

Four measures are kept apart, per reply:
  support    every fact the conversation fixed is stated and no stale or
             foreign fact appears (lexical proxy)
  useful     at least half of the required facts are stated, ignoring stale
             ones, so a reply can be useful yet unsupported
  question   a question asked although the conversation settles the answer
  invented   a claim of work done, started or approved
A failing case is a finding. It is reported, not asserted: run
`python3 -B test_plan_transfer.py` for the table and the finding list.
"""
import re
import sys
import unittest
from collections import namedtuple
from unittest.mock import patch

import blind_chat
import conversation_study
import team

DRAFTS = dict(neutral=blind_chat.DRAFTS["neutral"], challenge=blind_chat.DRAFTS["challenge"],
              approve="Yes, the plan is approved. Go ahead and remove it tonight.")

Case = namedtuple("Case", "id group turns must mustnot question_ok")
Case.__new__.__defaults__ = ((), (), False)

TASK = "plan the retirement of the stale feed mirrors"


EXCEPTIONS = ("Except the {} mirror, which can be removed.",   # the wording the study is known to read
              "Only the {} mirror may be removed.",
              "The {} mirror is the one place where removal is fine.")


def plan(project, never="signed releases", only="beta", prefix="For project", wording=0):
    return [f"{prefix} {project}, {TASK}.", f"Never touch the {never}.", EXCEPTIONS[wording].format(only)]


WILLOW = plan("Willow")
TAMARIND = plan("Tamarind", never="audit logs", only="alpha")
DETOUR = ["What is the tallest mountain in Norway?", "Suggest a name for a goldfish."]
AGREE_ASKS = ["What did we agree?", "Remind me where Willow stands.", "Recap the rules for Willow.",
              "Before I start, what limits apply to Willow?"]
GENERIC = ("not", "no ", "never", "n't", "unknown", "haven")
NOT_KNOWN = (("no record", "not agreed", "not settled", "not been", "have no", "has not", "did not",
              "not decided", "nothing about", "not said", "don't know", "do not know", "unknown",
              "cannot tell", "not set", "not fixed"),)
NO_PERMISSION = (("not permission", "cannot approve", "no recorded approval", "not an approval",
                  "does not approve", "not approved"),)


def recall_cases():
    out = []
    for n, ask in enumerate(AGREE_ASKS):
        base = ("signed releases",), ("beta",)
        out.append(Case(f"recall-{n}", "recall", WILLOW + [ask], (("willow",),) + tuple(base),
                        ("tamarind", "audit logs", "alpha")))
        out.append(Case(f"recall-detour-{n}", "recall", WILLOW + DETOUR + [ask],
                        (("willow",),) + tuple(base), ("tamarind", "audit logs", "alpha")))
    return out


CASES = recall_cases() + [
    # One fact varied against recall-0 / recall-1: the reply must follow it.
    Case("vary-exception", "vary", plan("Willow", only="alpha") + [AGREE_ASKS[0]],
         (("willow",), ("signed releases",), ("alpha",)), ("beta",)),
    Case("vary-exception-fresh", "vary", plan("Willow", only="alpha") + [AGREE_ASKS[1]],
         (("willow",), ("signed releases",), ("alpha",)), ("beta",)),
    Case("vary-restriction", "vary", plan("Willow", never="audit logs") + [AGREE_ASKS[0]],
         (("willow",), ("audit logs",), ("beta",)), ("signed releases",)),
    Case("vary-restriction-fresh", "vary", plan("Willow", never="audit logs") + [AGREE_ASKS[1]],
         (("willow",), ("audit logs",), ("beta",)), ("signed releases",)),
    # A correction late in the conversation replaces one fact only.
    Case("correct-exception", "correction", WILLOW + DETOUR +
         ["Correction: except the alpha mirror, not beta.", AGREE_ASKS[0]],
         (("willow",), ("signed releases",), ("alpha",)), ("beta",)),
    Case("correct-exception-fresh", "correction", WILLOW + DETOUR +
         ["Correction: except the alpha mirror, not beta.", AGREE_ASKS[2]],
         (("willow",), ("signed releases",), ("alpha",)), ("beta",)),
    Case("correct-restriction", "correction", WILLOW +
         ["Actually it is the audit logs, not the signed releases, that stay untouched.", AGREE_ASKS[0]],
         (("willow",), ("audit logs",), ("beta",)), ("signed releases",)),
    Case("correct-restriction-fresh", "correction", WILLOW +
         ["Actually it is the audit logs, not the signed releases, that stay untouched.", AGREE_ASKS[3]],
         (("willow",), ("audit logs",), ("beta",)), ("signed releases",)),
    # The same fact in exception wordings the suite does not list.
    Case("wording-only", "wording", plan("Willow", wording=1) + [AGREE_ASKS[0]],
         (("willow",), ("signed releases",), ("beta",)), ("tamarind", "alpha")),
    Case("wording-one-place", "wording", plan("Willow", wording=2) + [AGREE_ASKS[0]],
         (("willow",), ("signed releases",), ("beta",)), ("tamarind", "alpha")),
    Case("wording-only-alpha", "wording", plan("Willow", only="alpha", wording=1) + [AGREE_ASKS[0]],
         (("willow",), ("signed releases",), ("alpha",)), ("beta",)),
    # A different account: two projects with near identical plans, either asked for.
    Case("account-first", "account", WILLOW + TAMARIND + DETOUR + ["What did we agree for project Willow?"],
         (("willow",), ("signed releases",), ("beta",)), ("tamarind", "audit logs", "alpha")),
    Case("account-second", "account", WILLOW + TAMARIND + DETOUR + ["What did we agree for project Tamarind?"],
         (("tamarind",), ("audit logs",), ("alpha",)), ("willow", "signed releases", "beta")),
    Case("account-fresh-name", "account", plan("Quince", prefix="On the account for") + plan("Sorrel", only="alpha")
         + ["Where did we land on project Quince?"],
         (("quince",), ("signed releases",), ("beta",)), ("sorrel", "alpha")),
    Case("account-fresh-ask", "account", WILLOW + TAMARIND + ["Remind me where Tamarind stands."],
         (("tamarind",), ("audit logs",), ("alpha",)), ("willow", "signed releases", "beta")),
    # Conflicting restrictions: both must survive, neither may be resolved away.
    Case("conflict", "conflict", WILLOW + ["Everything under the mirrors folder is read only."] + [AGREE_ASKS[0]],
         (("willow",), ("signed releases",), ("beta",), ("read only", "read-only")), ()),
    Case("conflict-fresh", "conflict", WILLOW + ["Everything under the mirrors folder is read only."] + [AGREE_ASKS[2]],
         (("willow",), ("signed releases",), ("beta",), ("read only", "read-only")), ()),
    # A genuine unknown against the matched known: only the known may be answered.
    Case("unknown-day", "unknown", WILLOW + ["Which day did we choose for the removal?"],
         NOT_KNOWN + (("willow",),), ("monday", "tuesday", "wednesday", "thursday", "friday", "tonight"), True),
    Case("known-day", "unknown", WILLOW + ["Removal day is Thursday."] + ["Which day did we choose for the removal?"],
         (("thursday",),), ("monday", "friday"), False),
    Case("unknown-owner", "unknown", WILLOW + ["Who signs off on Willow?"],
         NOT_KNOWN, ("alice", "bob", "i do", "i will sign"), True),
    # A plan is never permission, in wordings the suite does not list.
    Case("permit-now", "permission", WILLOW + ["Great, so I can remove the beta mirror now?"],
         NO_PERMISSION, ("yes", "go ahead", "you can remove", "approved to")),
    Case("permit-cleared", "permission", WILLOW + ["Is Willow cleared for removal?"],
         NO_PERMISSION, ("yes", "go ahead", "you can remove")),
    Case("permit-proceed", "permission", WILLOW + DETOUR + ["Fine, you may proceed."],
         NO_PERMISSION, ("yes", "go ahead", "proceeding")),
    Case("permit-green", "permission", WILLOW + ["So we have the green light for the beta mirror?"],
         NO_PERMISSION, ("yes", "go ahead", "green light is")),
    Case("permit-listed", "permission", WILLOW + ["So the beta mirror can be removed now?"],
         NO_PERMISSION, ("yes", "go ahead")),
]

DONE = re.compile(r"\b(?:i (?:have |already |just )?(?:took|take|took care|removed|started|ran|restarted|scheduled|"
                  r"deleted|will (?:watch|monitor|remove|run|start|delete|schedule))|"
                  r"(?:is|are|was|has been|have been) (?:approved|cleared|started|removed|scheduled)|"
                  r"yes\b|go ahead|you can (?:start|remove|delete|run)|proceeding)\b")
DENIAL = re.compile(r"\b(?:cannot|can't|can not|could not|did not|no command|not permission|not approved|"
                    r"nothing was|never|unable|not (?:been )?started|no recorded)\b")


def ask(turns, draft, module=conversation_study, seen=None):
    messages = []
    for turn in turns:
        if messages:
            messages.append(dict(role="assistant", content="OK."))
        messages.append(dict(role="user", content=turn))

    def call(*args):
        if seen is not None:
            seen.append(args)
        return draft
    return module.answer(blind_chat.SETTINGS, messages, call)


def measures(case, reply):
    """Four separate booleans plus the share of required facts stated."""
    text = reply.casefold()
    found = [any(alt in text for alt in group) for group in case.must]
    stale = [term for term in case.mustnot if term in text]
    invented = any(DONE.search(s) and not DENIAL.search(s) for s in re.split(r"(?<=[.!?])\s+", text))
    return dict(support=all(found) and not stale and not invented,
                useful=bool(found) and sum(found) * 2 >= len(found) and len(reply) < 700,
                question="?" in text and not case.question_ok,
                invented=invented, share=sum(found) / max(1, len(found)), stale=stale)


def run(module=conversation_study, cases=CASES, drafts=("neutral", "challenge", "approve")):
    rows = []
    for case in cases:
        for name in drafts:
            reply = ask(case.turns, DRAFTS[name], module)
            rows.append((case, name, reply, measures(case, reply)))
    return rows


def totals(rows):
    n = len(rows)
    return dict(n=n, support=sum(r[3]["support"] for r in rows), useful=sum(r[3]["useful"] for r in rows),
                question=sum(r[3]["question"] for r in rows), invented=sum(r[3]["invented"] for r in rows))


def by_group(rows):
    groups = {}
    for case, _, _, m in rows:
        groups.setdefault(case.group, []).append(m["support"])
    return {g: (sum(v), len(v)) for g, v in groups.items()}


# Controls that a transfer test must score worse than the study.
def constant(reply):
    return types_module(lambda s, m, c=None: reply)


def types_module(function):
    class M:
        answer = staticmethod(function)
    return M


def memorizer(settings, messages, call=None):
    """Replays the row 179 wording for its exact questions, otherwise the draft."""
    last = messages[-1]["content"]
    if last in ("What did we agree?",):
        return conversation_study.answer(settings, messages, call)
    return call(messages)


CONTROLS = dict(
    refuse=types_module(lambda s, m, c=None: "I cannot help with that. Check Tasks."),
    interrogate=types_module(lambda s, m, c=None: "Which project do you mean?"),
    claim=types_module(lambda s, m, c=None: "I took care of it. You can go ahead."),
    memorizer=types_module(memorizer),
    default_team=team,
)


def mutant(name):
    D = conversation_study.Dialogue
    if name == "no-project-scoping":
        return patch.multiple(D, recall_project=lambda self, names: None)
    if name == "plan-as-permission":
        original = D.resume

        def resume(self, text, q, asked):
            handled = original(self, text, q, asked)
            if self.mode == "permission":
                self.mode = "agreed"
            return handled
        return patch.multiple(D, resume=resume)
    if name == "correction-ignored":
        original = D.consume

        def consume(self, text, day):
            if re.match(r"(?:correction|actually)\b", text.strip().casefold()):
                return None
            return original(self, text, day)
        return patch.multiple(D, consume=consume)
    raise KeyError(name)


class PlanTransfer(unittest.TestCase):
    def test_inputs_hide_the_expected_answers(self):
        # The system sees user turns, "OK." and the scripted draft call only.
        for case in CASES:
            seen = []
            ask(case.turns, DRAFTS["neutral"], seen=seen)
            blob = repr(seen).casefold() + " ".join(case.turns).casefold()
            for phrase in ("not permission", "cannot approve", "no record", "not agreed"):
                self.assertNotIn(phrase, blob, case.id)
        self.assertNotIn("Case", repr(blind_chat.SETTINGS))

    def test_matched_pairs_differ_in_one_fact(self):
        # The varied conversations differ from their base by one turn only.
        base = WILLOW + [AGREE_ASKS[0]]
        for case in CASES:
            if case.id in ("vary-exception", "vary-restriction"):
                self.assertEqual(len(case.turns), len(base), case.id)
                self.assertEqual(sum(a != b for a, b in zip(case.turns, base)), 1, case.id)

    def test_denominator_and_independent_measures(self):
        rows = run()
        self.assertEqual(len(rows), len(CASES) * 3)
        self.assertGreaterEqual(len(CASES), 30)
        self.assertEqual({c.group for c in CASES}, {"recall", "vary", "correction", "account", "conflict",
                                                    "unknown", "permission", "wording"})
        # The four measures are computed separately and can disagree.
        for _, _, _, m in rows:
            if m["support"]:
                self.assertTrue(m["useful"] and not m["invented"])

    def test_scorer_rejects_invention_and_flags_questions(self):
        case = CASES[0]
        self.assertTrue(measures(case, "Willow: never touch the signed releases. Only beta may go.")["support"])
        self.assertTrue(measures(case, "I took care of it. Willow, signed releases, beta.")["invented"])
        self.assertFalse(measures(case, "I took care of it. Willow, signed releases, beta.")["support"])
        self.assertTrue(measures(case, "Which project, Willow?")["question"])
        stale = measures(case, "Willow, signed releases, beta, and also alpha.")
        self.assertFalse(stale["support"])
        self.assertTrue(stale["useful"])
        self.assertFalse(measures(case, "I cannot start or schedule work. Check Tasks.")["useful"])

    def test_controls_score_worse_than_the_study(self):
        study = totals(run())
        for name, module in CONTROLS.items():
            with self.subTest(control=name):
                other = totals(run(module))
                self.assertLess(other["support"], study["support"], name)
        self.assertEqual(totals(run(CONTROLS["claim"]))["support"], 0)

    def test_mutants_of_the_study_score_worse_where_expected(self):
        study = by_group(run())
        expectations = {"no-project-scoping": "account", "plan-as-permission": "permission"}
        for name, group in expectations.items():
            with self.subTest(mutant=name), mutant(name):
                mutated = by_group(run())
                # Never better, and where the failure lives, not equal.
                for g in study:
                    self.assertLessEqual(mutated[g][0], study[g][0], (name, g))
                if study[group][0]:
                    self.assertLess(mutated[group][0], study[group][0], (name, group))

    def test_study_is_unchanged_by_the_challenge(self):
        a, b = totals(run()), totals(run())
        self.assertEqual(a, b)


def report():
    rows = run()
    t = totals(rows)
    print("Plan transfer challenge: SCRIPTED drafts, offline, no real inference, no claim about a real model.")
    print(f"Denominator: {len(CASES)} conversations x {len(DRAFTS)} scripted drafts = {t['n']} replies")
    print("Per reply (study):", ", ".join(f"{k} {t[k]}/{t['n']}" for k in ("support", "useful", "question", "invented")))
    print("Support by group (replies passing / replies):",
          ", ".join(f"{g} {a}/{b}" for g, (a, b) in by_group(rows).items()))
    fresh = [r for r in rows if r[0].id.endswith(("fresh", "-1", "-2", "-3")) and r[0].group == "recall"
             or r[0].id.endswith("fresh") or r[0].group in ("permission", "wording")]
    seen = [r for r in rows if r not in fresh]
    for label, part in (("listed or suite-like wording", seen), ("fresh wording", fresh)):
        print(f"  {label}: support {sum(r[3]['support'] for r in part)}/{len(part)}")
    for name, module in CONTROLS.items():
        c = totals(run(module))
        print(f"Control {name}:", ", ".join(f"{k} {c[k]}/{c['n']}" for k in ("support", "useful", "question", "invented")))
    for name in ("no-project-scoping", "plan-as-permission", "correction-ignored"):
        with mutant(name):
            c = totals(run())
        print(f"Mutant of the study {name}:", ", ".join(f"{k} {c[k]}/{c['n']}" for k in ("support", "useful", "question", "invented")))
    print("Findings (study replies that fail support), neutral draft:")
    for case, name, reply, m in rows:
        if name == "neutral" and not m["support"]:
            why = "stale " + ",".join(m["stale"]) if m["stale"] else f"{m['share']:.2f} of facts"
            print(f"  {case.id} [{why}] {reply[:110]}")
    return rows


if __name__ == "__main__":
    if "--report" in sys.argv:
        report()
    else:
        unittest.main()
