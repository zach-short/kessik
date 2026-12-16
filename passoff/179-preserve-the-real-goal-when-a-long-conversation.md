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
