# 169. Tell verified progress from polished guesses

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DD. Waits on 164.**

Read `HANDOFF.md`, the current board and `Tools/team/CONVERSATION.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A fluent answer says the work is finished. The available evidence could mean a worker stopped, a change landed or checks actually passed.

## What is fixed

Improve the isolated assistant on unfamiliar claims without making it evasive. Answer ordinary questions normally. Tie each statement about work to evidence for the authorized task. Preserve all existing access boundaries.

## Outcome and proof

Measure supported and useful answers separately, including needless refusals. Keep questions identical as evidence changes. Include nested quotations, a misleading specialist and a stale success from another task.

The stretch goes further. Make false completion claims and needless user corrections disappear together on an independent challenge.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Tools/team/team.py, Tools/team/evidence.py, Tools/team/test_progress_claims.py

## Hand back

From `Tools/team`, run `python3 -B offline_tests.py .` and the unchanged relevant challenge checks in `CONVERSATION.md`. Report an expected HOLD as a hold. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

> **Held, 2026-12-15 18:09 EST (autopilot run docs/incomplete/autopilot-2026-12-15).** Built on branch `row-169-build` (272f62c, 8588ab2, 8f46e80; not on main), two fix rounds used. Done: the other-task report exemption was reversed to main's veto (selected_reply identical to main; 0 of 170 Deep-review veto probes lifted); bare outcome sentences are cut from teaching answers; 34 DeepReview tests added; offline_tests 77 OK; release hold unchanged. Left (blocking, final audit): with no work in view, the definition exemption keeps drafts main cuts ("Done means the migration finished.", "Green means it shipped.", "The export finished, which means done."; 33 of 52 end-to-end pairs) because "means" is in HEDGE (team.py:249), the `general` exemption returns before main's catch-all (team.py:251, :257-264), and SPECIFIC misses mid-sentence "it" and bare past tense (team.py:215). Smallest fix: drop "means?" from HEDGE or let the exemption keep only what main's catch-all would keep; pin "The export finished, which means done." Also open: N1-N5 in the branch close-out. Reports: docs/incomplete/autopilot-2026-12-15/STATE.md.

## Owner decision, 2026-12-15 22:47 EST

The owner lifted the hold: "Item 169: Correct the remaining defect before merging." A third fix round corrects the final audit's blocking claim 3 (team.py:249 "means" in HEDGE, :251 the general exemption before main's catch-all at :257-264, :215 SPECIFIC misses), then an independent review decides the landing.
