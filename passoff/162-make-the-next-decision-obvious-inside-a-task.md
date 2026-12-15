# 162. Make the next decision obvious inside a task

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DB. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I check an overnight task at 2 a.m. The worker has printed hundreds of lines since I last looked. I have ten seconds to decide whether to go back to sleep.

## What is fixed

Tell me what changed, whether anyone needs me and what remains unverified. Preserve access to the full evidence. A worker paused for input and a worker running checks must be distinguishable.

## Outcome and proof

Measure time and wrong decisions from opening the task to identifying the next responsible person. Compare a waiting question, stale progress, a failed check and a verified result with similar final lines.

The stretch goes further. Let me make the right call on the first screen even with the largest supported text and two workers on the same project.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/Features/Assistant/TaskThreadView.swift, Kessik/Features/Assistant/JobFollow.swift, KessikTests/JobActivitySheetTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.
