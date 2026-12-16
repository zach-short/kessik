# 177. Make a completed task answer what actually changed

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DB. Waits on 172.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A worker announces success after a partial result. I want to know what I can use, which checks ran and whether anything still needs my approval.

## What is fixed

Make the result, its evidence and outstanding decisions clear without reviewing the transcript. Preserve existing approval rules. If the data proves only a stop or a partial result, describe that accurately.

## Outcome and proof

Measure time and incorrect decisions about whether work is ready. Compare a genuine pass, a skipped check, a later failed verification and a partial change with the same optimistic final line.

The stretch goes further. Let me close a routine verified task with confidence and catch every misleading success in the same review session.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/Features/Assistant/TaskThreadView.swift, Kessik/Features/Assistant/JobFollow.swift, KessikTests/JobActivitySheetTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified before editing.** The pre-change code at ffef130 drew the same screen for a genuine
pass in test output, a skipped check, a later failed check, a partial change and a plain stop:
"Your turn: the worker stopped", then "Worker: Result: Done. All tests pass.", then "Not
verified". The owner had to open Reader to learn which checks ran. The verified README branch
also ran before the permission check, so a verified job with a permission menu on screen would
have hidden the pending approval.

**What changed.**
- `JobFollow.swift`: `WorkEvidence` reads the worker's visible screen. It counts only tool output
  under a `⏺ Bash(...)` check (test, build, lint, verify and similar) or a file edit, and never the
  worker's own words. Each check gets passed, failed, skipped or result not shown, and a check
  that ran before a later applied edit is marked as stale. Edits that errored or were rejected
  are listed as not applied.
- `JobActivitySheet.swift`: the sheet stores this evidence on each pane read and clears it when
  the read fails or the session ends. For a finished turn, `TaskBrief` puts the answer first. It
  is either "Your turn: not ready" with the reason (a later check failed, part of the change did
  not apply, a check was skipped, checks ran before the last change, a result is not shown, no
  check ran), or "Ready for review. Checks on screen ran clean." with "This phone ran none of
  these checks." Below the headline it lists the checks and changes, and then quotes the worker.
  A finished job without a screen says "No check could be read". Setup and permission prompts
  now come before the verified branch. Only the README check still says Verified, and review
  rules, Mark done and the reply checks are unchanged.
- `TaskThreadView.swift`: no change needed.

**Measured** with `CompletedTaskAnswerTests` (KessikTests/JobActivitySheetTests.swift). The
frozen set contains 7 cases, each ending "Result: Done. All tests pass.", and the expected answers
and deciding words are kept apart from the code. The reader decides at the first readiness cue
(200 words a minute, 2 s a screen, Reader costs 2 steps + 4 s + reading the pane). The baseline
screens were recorded by running the ffef130 code (run took about 120 s with the build).
- Baseline: 4/7 wrong at the first cue (cases 3 to 6 read as ready), 1/7 wrong for a cautious
  reader (case 2, a real pass, read as not ready), 5/7 need the transcript, 17 steps, 140.3 s.
- After: 0/7 wrong for both readers, 0 transcript opens, 7 steps, 34.2 s (4.1x less time).
- Unseen (7 cases written with the frozen set and not tuned against): 0/7 wrong, 0 transcript
  opens, 35.7 s. These cases cover a finished job, a stale check, a fix after a failure, a
  verified job with a permission menu, a rejected edit, cut-off output and partly skipped tests.
  No baseline was recorded for the unseen cases.
- Mutations across all 14 cases (after: 0 wrong): trusting the final line 8 wrong, a skip counted
  as a pass 2 wrong, a hidden approval 2 wrong.
- Gates: `xcodegen generate`, `scripts/check-public.sh` clean, full Kessik Home suite 530 tests
  with 0 failures and 1 skipped (119 s), Kessik scheme build succeeded (93 s), `git diff --check`
  clean.

**Stretch.** Over all 14 cases in one session, there were 0 wrong decisions and 0 transcript
opens, and the routine README pass reads as ready. This was met by candidate 1 of 6, so tuning
stopped there. A 10x time ratio is not reachable under this reader model and is unproven. Each
case needs at least the task and the headline (about 12 words, about 3.6 s), so 7 cases take at
least about 25 s against a baseline of 140 s, which caps the ratio at about 5.6x.

**Owed and limits.**
- Only the visible screen is read, so a check that scrolled off counts as "no check".
- Check detection uses command words and output patterns, so an unusual runner may show "result
  not shown".
- A worker can still print fake tool output with `echo`.
- Nothing here has been tested on a phone. The next test is a real haiku job in the sandbox that
  stops after a skipped check, opened on the phone.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-177-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 530 tests, 1 skipped, 0 failures; Kessik build succeeded). Frozen 7 tasks with the same optimistic final line: wrong first-cue readiness 4/7 -> 0/7, careful reader 1/7 -> 0/7, Reader opens 5 -> 0, steps 17 -> 7, modelled time 140.3 -> 34.2 s; 7 unseen cases 0/7 wrong. Mutants (trust final line 8 wrong, skipped as passed 2, hidden approval 2) fail testPlausibleFailuresScoreWorse.
- Coordinator decisions: keep "Ready for review. Checks on screen ran clean." with "This phone ran none of these checks." (reversal: only the README check says ready); the task list still says "Ready for review" for a finished job with no readable check, a follow-up for a row that owns TasksView.
- Open: only the visible screen is read (scrolled-off checks count as none); detection relies on command words; a worker could fake output with echo; the reading model and fixture screens are the builder's own; a 10x time cut is unproven and estimated near a 5.6x cap.
- Not verified: no phone test; no independent review.
