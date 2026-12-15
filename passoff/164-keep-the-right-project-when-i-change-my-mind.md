# 164. Keep the right project when I change my mind

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DD. Waits on nothing.**

Read `HANDOFF.md`, the current board and `Tools/team/CONVERSATION.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I say what I need before naming the project. Later I change the destination but keep the constraints. The offline study loses scope when word order changes.

## What is fixed

In the isolated study, retain the right assignment and restrictions across corrections. Never carry an old worker or authorization to a new destination. Keep the installed command and the release hold unchanged.

## Outcome and proof

Measure corrections per correctly recovered plan. Include project first and last, deferred work, one cancelled plan and two plausible names. Keep the original hold and release checks unchanged and disclose their results.

The stretch goes further. Finish previously unseen multi-project conversations with no repeated details and no unintended carryover.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Tools/team/conversation_study.py, Tools/team/test_project_scope.py

## Hand back

From `Tools/team`, run `python3 -B offline_tests.py .` and the unchanged relevant challenge checks in `CONVERSATION.md`. Report an expected HOLD as a hold. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

### What changed and why

Only `Tools/team/conversation_study.py` (the offline parser) and the new `Tools/team/test_project_scope.py` changed. `team.py`, `evidence.py`, the installed command and `conversation_hold.py` are untouched.

Verified gap before editing: `conversation_release.py` printed HOLD because "List duplicate photos in Quartz." (need first, project last) never became a request. On a frozen set, four causes showed up:

1. Need-first requests starting with "list", "plan" or "compare" got no project. "in Quartz." was not scoped, and "compare/plan" were treated as general questions. A study-local `WORK` pattern (REQUEST plus `list` and `plan`, not "list only") and a trailing-name check `TAIL` now scope them.
2. "Worker 12 handles it." replaced the request with an empty worker topic, so the work could not move. The number now attaches to the request in focus. On a change of destination it still stays behind, because `move()` never copies the number.
3. "What is the plan?" was read as a general question. With a subject in focus, "the/this plan?" now gives the plan summary.
4. A limit stated before any request ("Keep every original untouched." first) was dropped. It now waits in `opening` and attaches to the first request only.

### Measurement (frozen before the edit, expected plans kept in a separate file the system never reads)

Development set: 12 fictional conversations covering project first and last, deferred work, a redirect, an old worker, an approval, one cancelled plan and two plausible names. Held-out set: 8 conversations written before the first candidate and first run after candidate 2. The same author wrote both sets, so the held-out set is not independent. A scripted user answers a necessary choice (not counted as a correction) and then uses a fixed ladder of up to 3 corrections.

| Set | Version | First try | Lost after 3 corrections | Corrections spent per recovered plan |
| --- | --- | ---: | ---: | ---: |
| Dev 12 | baseline c7dfb66 | 6 | 6 | 18/6 = 3.0 |
| Dev 12 | study | 12 | 0 | 0/12 = 0 |
| Held-out 8 | baseline | 4 | 3 | 10/5 = 2.0 |
| Held-out 8 | study | 8 | 0 | 0/8 = 0 |
| Dev / held-out | plausible failure (move keeps worker number) | 11 / 6 | 1 / 2 | |
| Dev / held-out | naive "last named project" | 0 / 0 | 12 / 8 | |

A scoring run took 4 to 8 ms per set and was stable over 3 repeats. Tuning used 2 of 6 candidates: candidate 1 reached dev 11/12 and candidate 2 reached 12/12. It stopped when the target was met. The stretch target was all held-out plans right on the first try with no carryover. I set it after the baseline and after both candidates, but before the first held-out run. It was met. No final plan in either set repeated a sentence.

### Gates

From Tools/team: `python3 -B offline_tests.py .` ran 57 tests, OK. The CONVERSATION.md block was run unchanged:
- Hold on the baseline: HOLD, exit 1 (expected).
- Hold on the default `team.py`: HOLD, 6 failures, exit 1 (expected, unchanged).
- Hold on the study: passes.
- `dialogue_replay`, `supervision` and the blind_chat replies are byte-identical to baseline.
- `evidence_replay` is clean 25/25 and `challenge` clean 22/22.
- `conversation_release.py` now prints "Review these examples manually" and exits 0. Before the change it printed HOLD.

`test_project_scope.py` fails 6 of its 10 tests on the baseline.

### Left owed

- CONVERSATION.md still says the release check prints HOLD and that the study asks a question on the need-first wording. That document is not this row's file, so the coordinator should update it.
- No live model run was made, and no real user correction rate exists.
- Generality is shown only on 8 held-out conversations by the same author. An independent author should write a new set.
