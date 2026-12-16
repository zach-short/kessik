# 178. Make stale task information impossible to mistake for live work

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DC. Waits on 173.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

My Mac goes offline while an important task is still visible. I need to know which decisions are safe to make.

## What is fixed

Keep useful prior information recognizable as old. Distinguish no results from a failed read and make a safe recovery obvious. Preserve the approved Jobs and Drafts layouts and frozen milestone checks.

## Outcome and proof

Measure wrong state judgments and actions to recover. Compare first failure, partial success, repeated failure, a true empty list and a change of account. No retry may write data.

The stretch goes further. Let me recover from an interruption with no lost context, duplicate request or false empty state across Home and Tasks.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/TideHome.swift, Kessik/Features/Assistant/TasksView.swift, Kessik/Features/Assistant/ListReadStatus.swift, KessikTests/TaskUITests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified before editing.** Read the real paths. Home: when the assistant link drops, Shell
sets `focusTask = nil` without setting `taskReadFailed`, so the task on screen vanished and Home
said "What is on your mind?", a true-empty claim for a read that never happened. After a thrown
read, Home said "Your tasks did not load" but its primary button was "Open chat", which reads
nothing. A task still passed in while the link was down was drawn as live. Tasks: a retry clears
`failure` while it reads, so old rows were relabelled "Updating tasks..." as if live; the old banner
named no age and no count of failed reads; a first read that got the jobs but not the notes said
the tasks were out of date (the tasks were current); with no Mac the banner offered "Try again".

**What changed.** `ListReadStatus.swift`: `ListReadState` (checking, live, old, partial, failed,
empty), `ListReadRecovery` (none, wait, readAgain, chooseMac; declared commands are reads only)
and `ListReadHistory`, which watches the values JobsView passes and keeps, per account, the time of
the last good read and the failures in a row. The banner draws from it only when a list passes a
state, so Drafts and the archive keep their drawing. `TasksView.swift`: keeps the history (reset on
account change) and passes state, age, count and Mac. `TideHome.swift`: `HomeRead.judge` adds the
link state to what Shell passes; `HomeKept` keeps the last live task per account with its time, and
shows it labelled "Last read N minutes ago, may have changed" when a read fails or the link is down.
The primary button becomes "Open Tasks" (reads only) or "Checking your Mac" while connecting. A
connected, good read of nothing keeps the item 163 words.

**Measured (frozen set of 17 sequences, 58 steps; expected answers only in `StaleReadTests`).**
Baseline, a branch-by-branch transcription of ddaa334: 27 of 58 steps wrong, 61 wrong fields
(state 20, recovery 18, task kept 7, age 16), scored in about 1 ms. After: 0 of 58, 0 fields, about
3 ms. Unseen: seeded random sequences of JobsView and Shell behaviour, seeds 1-300, 13,668 steps,
0 rule breaks. Nine mutations each score worse than the code (failed read as empty, Tasks and Home;
old as live, Tasks and Home; no age; another account's task on Home; another account's history in
Tasks; retry during a read; Home forgetting the task). One reviewed change to the frozen set before
the final run: an idle link with nothing reading expects "read again", not "wait" (2 steps); the
baseline scores 61 either way. Targeted runs took 24 to 42 s; the full suite 236 s.

**Left owed.** (1) Shell, not owned: at the start of each Home read Shell passes `nil` with the link
connected and no failure, which Home cannot tell from a true empty, so "What is on your mind?" can
flash before a read finishes. Fix needs a reading flag from Shell. (2) JobsView, not owned: every
successful list read, including Try again, runs `archiveDone`, which sends `job-archive` for jobs
already seen done and past due. That is a write on a retry path; owner's call whether it stays.
(3) The kept task's age starts when Home first saw that exact item, so an unchanged task polled for
a while shows an older age than its last read (errs toward "older"). (4) Stretch (no lost context,
no duplicate request, no false empty across Home and Tasks): not attempted beyond the required
result, since items (1) and (2) sit in Shell and JobsView. Unproven; next test: a Shell reading flag
scored on the same frozen set plus a recovery sequence across a Home to Tasks switch.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-178-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 546 tests, 1 skipped, 0 failures; Kessik build succeeded). StaleReadTests 17 frozen sequences, 58 steps: wrong steps 27 -> 0, wrong fields 61 -> 0; seeds 1-300 (13,668 steps) 0 rule breaks; nine mutants each score worse; a recovery command that writes fails a test. Frozen set changed once before the final runs (2 steps: idle link expects "read again"); the before score is 61 either way.
- Open, defect outside this row: every successful list read in JobsView, Try again included, runs archiveDone and can send job-archive, so a retry can write (the item says no retry may write data); owner's decision. Also open: Home can flash "What is on your mind?" while Shell starts a read (needs a reading flag in Kessik/App/Shell.swift); Home overstates the age of an unchanged task; stretch not attempted (0 of 6).
- Not verified: no device, VoiceOver or screen walk; no independent review.
