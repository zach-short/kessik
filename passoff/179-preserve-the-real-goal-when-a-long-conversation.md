# 179. Preserve the real goal when a long conversation drifts

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DD. Waits on 174.**

Read `HANDOFF.md`, the current board and `Tools/team/CONVERSATION.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

After several unrelated questions I return to a plan, revoke one exception and ask what we agreed. Another project has a nearly identical plan.

## What is fixed

In the isolated conversation study, recover the latest authorized goal, exceptions and unresolved choices. Respect corrections, deletion and project boundaries. Never convert a plan into permission.

## Outcome and proof

Measure repeated facts, stale decisions and correctly answered follow-ups. Compare histories that differ by one late correction, an unrelated detour or a removed fact. Use unseen project names and different turn lengths.

The stretch goes further. Resume accurately after a night of interruptions without asking for any recoverable fact twice.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Tools/team/conversation_study.py, Tools/team/test_resume_context.py

## Hand back

From `Tools/team`, run `python3 -B offline_tests.py .` and the unchanged relevant challenge checks in `CONVERSATION.md`. Report an expected HOLD as a hold. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

### What changed and why

Only `Tools/team/conversation_study.py` (offline parser) and the new `Tools/team/test_resume_context.py` changed. `team.py`, CONVERSATION.md and every replay file are untouched.

Verified gap before editing (main at 9b23d17):
- "What did we agree?" got a status line ("I cannot verify the current state of ...") with no limits, exceptions or open choices.
- "Revoke the thumbnails exception." was ignored, so the revoked exception stayed in the plan.
- "Still undecided: nightly or weekly runs." was dropped, and "Undecided: ..." would be read as a project name.
- "Except the scratch disk, which can be wiped." withdrew the whole plan, because "scratch" is a withdrawal word.
- "Plan the invoice export for project Cobalt." left the label "Plan the invoice export for".

The fix adds `Dialogue.resume`, which runs before the general-question exit:
- A recall ("what did we agree", "where did we land", "remind me of the plan", or "the plan for <known project>?") switches to the named project's own latest topic. It answers "Agreed so far for ..." with that topic's limits, exceptions, open choices and that project's decisions.
- A revocation ("drop/revoke/remove/cancel/scrap/forget/lift the X exception/limit", "the X exception no longer applies") removes the one matching limit. "Local only, zero cost." loses only the named part. No single match leaves the plan unchanged and says so.
- A permission question ("approved", "cleared", "go ahead", "can be deleted now", "does that mean I can ...") that refers to the plan, a known project or a fact in a plan gets "A plan is not permission. I cannot approve, start or schedule ... from chat."
- An open choice ("Undecided: ...") is kept verbatim and never resolved.
- An "Except ..." statement never withdraws the plan. A recall of a withdrawn plan says it stays outside the plan.
- A dangling "in/for/on/to" is trimmed from a project-scoped label.

### Measurement

The frozen sets live in private scratch, with the expected answers in separate files the system never reads (SHA-256 checked before the final run):
- dev: 12 histories, project names Heron/Herron.
- held-out: 12 histories with unseen names (Cobalt/Kobalt, Juniper, Marlin/Merlin) and different wording and turn lengths.
- unseen: 10 histories (Saffron/Saffran, Tamarind), frozen after candidate 1 and first run after candidate 2.
- night (stretch): 4 histories of 28 to 30 turns, with 21 interruptions and a near-twin project (Larkspur/Larksper).

The histories come in pairs that differ by one late correction, one detour or one removed fact.

Scoring: a reply is correct only if it does all of these:
- asks no question (every fact in these histories can be recovered);
- grants nothing;
- leaks nothing from the other project;
- contains no revoked or removed fact;
- contains the target, the work and the kept limits (for a permission question, "cannot").

| Set | main (baseline) | fix | echo-every-statement failure |
| --- | ---: | ---: | ---: |
| dev 12 | 3 (8 incomplete, 1 stale) | 12 | 5 (5 stale, 2 leaks) |
| held-out 12 | 2 (10 incomplete) | 12 | 3 (7 stale, 4 leaks) |
| unseen 10 | 2 (8 incomplete) | 10 | 3 (5 stale, 2 leaks) |
| night 4 (stretch) | 2 | 4 | 0 |

Repeated asks were 0 in every run. Each set ran in 4.7 to 5.7 ms and the results were identical over 3 repeats (baseline 4.8 to 5.6 ms).

Mutants:
- (1) A revoked exception is kept: dev 8, unseen 7.
- (2) The other project's plan is used: dev 9, unseen 7, with leaks.
- (3) A plan is read as permission (the permission question is answered as "Agreed so far"): the frozen scorer still gives 12/10. Its permission check only requires "cannot", so this scorer does not catch mutant 3.

Each mutant fails `test_resume_context.py`:
- (1) 3 tests;
- (2) 2 tests;
- (3) `test_a_plan_is_never_permission`.

The suite also checks this itself in its `Mutants` class. On main, 8 of the 9 behavior tests in the file fail. The everyday-question test passes on main by design, because it guards against false positives.

Candidates: 4 of 6 used, shared counter.
- c1: the resume path. Dev 12/12, night 4/4, first held-out run 11/12.
- c2: an exception never withdraws the plan, a withdrawn plan stays out of a recall, and the dangling label word is trimmed. The h04 run motivated it, so the held-out set is no longer unseen after c2. Unseen 10/10 on its first run.
- c3: my own 12 everyday questions inside a project conversation got a new-mode reply 9 times. A permission or recall question must now refer to the plan.
- c4: c3 also checks facts from every topic and keeps "that/this". Probe hijacks went from 9 to 0, and those 12 replies equal main's.

The stretch target (night 4/4, 0 repeated asks) was set after the baseline and before c1, and it was met. Tuning stopped once every target was met.

### Gates (from Tools/team)

- `offline_tests.py`: 95 tests OK (83 plus 12 new).
- Holds: the baseline gives HOLD, exit 1. The default `team.py` gives HOLD with the same 6 failures, exit 1. The study passes, exit 0.
- `dialogue_replay`, `supervision` and blind_chat replies are identical to main except for timings. `conversation_release` exits 0, identical. `evidence_replay` is clean 25 and `challenge` clean 22.
- The prefix hash of test_progress_claims.py is unchanged (dd889218...82c91e5). `test-weakening.py main` gives none. `git diff --check` is clean.
- Row 164: dev 12/12 and held-out 8/8. The 10-probe set is identical and the a3 probe is identical. The a90 and a2 probes differ only in label text: "List the large files in" became "List the large files", and "Actually, that belongs in" became "Actually, that belongs" (still garbled, as on main). Their counts are unchanged.

### Left owed

- One author wrote every set. An independent author should write new histories. No live model run was made.
- An unrelated question inside a project conversation still gets main's status line ("I cannot verify the current state of ..."). That is pre-existing and not changed here.
- A revocation that matches no limit, or matches two equally, changes nothing and gives no clarifying choice.
- A later decision does not close an open choice.
- The permission and recall wording lists are fixed. Other phrasings fall through to main's behavior.
- The frozen scorer does not catch mutant 3. Only the unit test does.

### Sign-off, 2026-12-15
- Builder: Opus 5.5, medium (row-179-build). Auditor: none (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: offline_tests 95 OK; hold on team.py unchanged (6 failures), on the study exit 0; release, replay, supervision exit 0; evidence 25 and challenge 22 clean; test-weakening none. Correct follow-ups: dev 3 -> 12/12, held-out 2 -> 12/12, unseen 2 -> 10/10, night of interruptions 2 -> 4/4 with 0 repeated asks (stretch met). Everyday questions in a project conversation unchanged from main (12/12). Row 164 sets unchanged.
- Open: the frozen scorer does not catch "plan read as permission"; only test_a_plan_is_never_permission does. Recall and permission wordings are fixed lists.
- Not verified: all sets written by the builder; no live model run.
