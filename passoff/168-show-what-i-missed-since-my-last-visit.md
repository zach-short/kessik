# 168. Show what I missed since my last visit

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DC. Waits on 163.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I return after eight hours. Most activity was routine. One task failed, another recovered and one has a question I already answered.

## What is fixed

Let me identify new decisions, material progress and unresolved problems from available evidence. Keep old and new distinguishable. Never infer that I read something or that work passed because it disappeared.

## Outcome and proof

Measure time to find each unresolved decision and count obsolete interruptions. Use out-of-order updates, repeated events, equal titles and a second account.

The stretch goes further. Let me understand an overnight run in one visit without reading a transcript or missing a real blocker.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/TideHome.swift, Kessik/Features/Assistant/TasksView.swift, KessikTests/TaskUITests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified before editing.** Tasks drew every job by project and recency with no line between
old and new. A frozen overnight run (routine noise, a failure, a recovery by a retry, a question
answered before leaving, a late copy of that question, a repeated job, equal titles, a job that
left the list, and a second account) was scored on the screen as drawn. Before: four of the five
open items at reading positions 2, 13, 16 and 19 (50 steps), the job that left the list missed
entirely, two obsolete flags (the late copy of the answered question and the retried failure),
and the repeated job drawn three times. Home showed the late copy as a waiting question.

**What changed.**
- `TasksView.swift`: `TaskDigest`, a pure value built from the jobs list and the existing per-Mac
  seen records (read only; no new store). The last visit is the newest time the owner opened or
  marked one of the listed jobs on this Mac. It lists the open items first (questions, failures
  nobody retried, jobs that left the list), each marked New or Earlier with project and job
  number, then new progress (results to review, retries, ended turns), under one summary line.
  A job that leaves the list without the owner archiving it here stays as "No longer listed. Not
  confirmed as read or passed." until the owner hides it. An older copy of a job never replaces a
  newer one, within a read or across reads. Nothing carries over to another account. A failure
  counts as retried only for a later job in the same project with the same full request. The list
  draws one row per job (the newest) and labels a retried failure with its retry.
- `TideHome.swift`: Home ranks and picks from the newest copy of each job, so a late copy of an
  answered question cannot come back as a waiting question. The settled order is unchanged.
- `KessikTests/TaskUITests.swift`: `OvernightDigestTests`, 7 tests. The expected answers live in
  the test only.

**Measured.** Same frozen run, same scorer. After: all five open items at positions 2 to 6 (20
steps, the minimum for this layout with one heading row; the absolute minimum for five items is
15), none missed, no obsolete flag. Summary line for the
run: "3 questions · 2 problems · 1 ready for review · 1 retried · 5 working". Scorer time:
baseline 13.3 ms, result 14.8 ms. Wall time per attempt: baseline run 1m50s, candidate 1 run
1m49s. Unseen cases: 300 seeded nights (repeats, late copies, equal titles, jobs that leave, a
second account) match an oracle written in the test, in about 1 s. Tuning stopped at candidate 1
of 6: it met the layout minimum.

**Mutation checks.** Each plausible failure fails its own test: a vanished job counted as read
(missing goes to `[#12]`), the last copy read winning over a newer one (the answered question
returns; 2 obsolete flags), carrying state across accounts (#12 and #40 cross over), and Home
without the newest-copy rule (gamma's answered question listed again).

**Questions answered.** New decisions, material progress and open problems are findable on one
screen in Tasks, with old and new marked, from available evidence only.

**Still owed.**
- Home cannot show the digest: Home receives only the live task and three suggestions from
  `Shell.swift`, which this row does not own. On the frozen run Home still omits the failure #4
  and the job that left the list. Next step: Shell passes the digest (or the jobs list) to
  `TideHome`.
- The seen records are keyed by Mac, not by Mac and login, so two logins on one Mac share a last
  visit. Fixing that touches `TaskLine.swift`.
- The last visit is a lower bound: opening Tasks without opening a task does not move it, so the
  digest can call more items New than the owner saw. After fix round 1 it is also fixed for the
  whole visit, so a long stay on the page keeps the old line.
- The "missing" memory lasts while the Tasks page stays loaded for the account. Keeping it across app
  launches needs a store; per the brief that was not built.
- Not checked on a screen or with VoiceOver: no screenshot or UI test of the new section.

**Gates.** `xcodegen generate` ok; `scripts/check-public.sh` clean (personal words list absent, so
only the generic half ran); `xcodebuild test -scheme "Kessik Home"` 487 tests, 0 failures, 1
skipped (480 before plus 7 new); `Kessik` scheme build succeeded; `git diff --check` clean.

### Fix round 1, 2026-12-15

- B1: the last visit is now fixed by the first read of the account. Repro on the frozen night
  (open #9 at 06:00): before the fix, since moved from 22:00 to 06:00 and #10 and #4 turned
  Earlier. After: since stays 22:00, #9 turns Earlier and #10, #4 and #12 stay New. The test
  failed first, then passed.
- N4: Done jobs are left out of the last visit, because the archive clock stamps them with the
  time of the read. The test failed first, then passed.
- N2: a Done job that leaves the list is not flagged. New test case. It passed before the fix too.
- The digest shows only with a visit record or a job that left the list. With no visit record
  the list already shows everything, and this also cleared two UI failures caused by this row
  (sampleDone, and testProjectChannelMenu).
- UI classes StateTests, PreviewTests, SpikeTests and FourScreenTests: 53 tests, 1 skipped. With
  this row, 21 failures; with this row's two source files at main's content, 20 failures. The
  same 7 tests fail both ways, and the state that drifts changes from run to run.
- Gates: 516 unit tests, 0 failures, 1 skipped; check-public clean; Kessik build succeeded; diff
  check clean. The frozen numbers are unchanged.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-168-build). Auditor: Opus 5.5, medium (row-168-audit, blocking: last visit moved when one item was opened). Fix rounds: 1. Re-audit: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0.
- Verdict: fix-round gates green (Kessik Home 516 tests, 1 skipped, 0 failures; Kessik build succeeded); B1 repro fixed with a test written first; N4 (Done jobs no longer move the last visit) and N2 (a vanished Done job is not flagged) tested; UI classes StateTests, PreviewTests, SpikeTests, FourScreenTests: the two failures row 168 caused are fixed, the rest also fail with main's sources.
- Open: Home cannot show the digest without Kessik/App/Shell.swift (rows 73, 97, 136); two logins on one Mac share a last visit (TaskLine.swift); vanished-job memory resets on relaunch and in select mode (JobsView.swift:72-80); the scorer reads a test-side layout model.
- Not verified: no screenshot or VoiceOver check of the new section; the fix was not re-audited.
