# 192. Make the task list and the task page agree on "Ready for review"

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator, from the 2026-12-15 run's open defect (RUNDOWN.md line 43; STATE.md line 373) and the 2026-12-16 scout.*

**Model: Mechanical (Sonnet 5.5). Lane DQ.**

## Why this exists

For a finished job with no readable check, the task list and the Home digest say "Ready for review", while the task page does not. The owner then opens a task expecting a review and finds nothing to review. One word for one state, everywhere.

## Where it is

- The list maps every `finished` job to `.ready` (Kessik/Features/Assistant/TaskLine.swift:40, word at :54) and the digest counts `.ready` as `.review` (Kessik/Features/Assistant/TasksView.swift:885, :990, :1016).
- The page shows "Ready for review" only for a finished embedded job that has not been reviewed, and "Test passed" when verified and reviewed (Kessik/Features/Assistant/JobActivitySheet.swift:882-885). Item 177's rule (2026-12-15) keeps "Ready for review. Checks on screen ran clean." with "This phone ran none of these checks."

## What is fixed

One shared rule decides the word for a finished job, used by the list, the digest and the page. Default, reversible: align the list and the digest to the page (the page is the newer rule). A finished job with no readable check gets a plain finished word in the list (for example "Finished") instead of "Ready for review". Reversal: align the page to the list.

## Files it owns

Kessik/Features/Assistant/TaskLine.swift, Kessik/Features/Assistant/TasksView.swift, Kessik/Features/Assistant/JobActivitySheet.swift, KessikTests/TaskLineTests.swift

## Done when

The Kessik gates are green. A table test over job states (finished with and without a readable check, verified, reviewed, embedded or not) shows the list, the digest and the page give the same word. A mutant that restores the old list mapping fails it.

## Close-out, 2026-12-16

Branch row-192-build. Update after the coordinator widened the files: the 13 old-rule tests are now updated (below) and the full suite is green (630 run, 0 failures).

**What changed.** One rule, `TaskLook.finishedWord(status:verified:reviewed:)` in TaskLine.swift: finished with a passed readable check and not reviewed says "Ready for review"; finished with none says "Finished"; reviewed says "Done", or "Test passed" when verified. The list (`TaskItem.stateWord`), the Home digest (new `Kind.finished`, summary "n finished") and the page (`JobActivityTarget.stateWord`, `shownWord`) all use it. New `TaskLook.State.finished` (neutral color, ring, rank after ready, in Today). The page no longer depends on "embedded".

**Baseline (main, table of 28 job states, the 14 finished-relevant combos shown by the 28):** list vs page differed in 16 of 28 cases; 4 finished cases differed (list "Ready for review" vs page "Done"/"Test passed"), and 1 more agreed only by saying "Ready for review" with no check (finished, embedded). Digest vs list: 0 differences. Result: 0 of 8 finished cases differ or overstate. The other 12 (approved "Working" vs "Starting", waiting-needs "Needs input" vs "Needs you", failed "Could not finish" vs "Could not start") are the page keeping the card's JobLook words; not part of this item, frozen by `testTheOtherStatesKeepTheirKnownPageWords`.

**Evidence.** TaskLineTests 15/15 pass (3 new). Mutant restoring `finished -> .ready`: 7 failures in the new tests. Full suite: 630 run, 13 failures, all in tests that assert the old rule. Kessik build exit 0, check-public clean, diff --check clean.

**Owed (files this row does not own).** TaskUITests.swift: lines 472, 494, 497, 745-748, 774-782, 876, 1068 (summary now "1 finished"), 2494 (Home state word "ready"); ChatCardTests.swift:504 plus ChatCardView.swift:862 (the "Opening does not accept it" note is only added for `.ready`, so a finished task with no check loses it; add `.finished`). Also failed jobs: list "Could not finish", page "Could not start".

### Follow-up changes (files widened by the coordinator)

- ChatCardView.swift:862: "Opening does not accept it" now also for `.finished`. ChatCardTests.swift:504 passes unchanged.
- TasksView.swift:484: the swipe "Done" now also for `.finished` (found in this pass: without it an unchecked finished job lost its swipe).
- TaskUITests.swift assertions, old -> new (every fixture is a finished job with no readable check; none is verified, so none keeps `.ready`):
  - :469 card word "Ready for review" -> "Finished" (card and list share TaskLook).
  - :494 state `.ready` -> `.finished`; :497 word "Ready for review" -> "Finished".
  - :745, :746, :748 (`testAFinishedJobIsReadyForReviewUntilSeen`) `.ready` -> `.finished`, word -> "Finished".
  - :771 loop expectation `.ready` -> `.finished`; :782 `.ready` -> `.finished` (opening leaves it unreviewed).
  - :876 sample jobs superset `.ready` -> `.finished` (samples 43 and 47 are unchecked finished jobs).
  - :1068 digest summary "1 ready for review" -> "1 finished".
  - :2494 Home label "W [ready]" -> "W [finished]".
  No assertion deleted or loosened; counts unchanged.
- Home code outside the list: TideHome.swift:427 and :679 switch on `.ready` only ("The result is ready for you to review.", "Review requested"); a finished job now falls to `default` (detail text / no label at :679). Not edited (not owned). Shell.swift has no finished or ready mapping (lines 1161, 1794 test working and needsInput only).
- Fixed after the board widened the files: `TaskLook.canMarkDone` (ready or finished) is the one rule for the swipe (TasksView.swift:484) and the thread bar (TaskThreadView.swift:52); test `testAFinishedJobWithNoCheckCanBeMarkedDone`. TideHome.swift left as is (finished falls to default text, no label). Previously noted: TaskThreadView.swift:52 showed the "Mark done" bar only for `.ready`, so an unchecked finished job has no Mark done button in its thread (swipe still works).

## Sign-off, 2026-12-16
Builder: Sonnet 5.5 (Mechanical, board tier), effort medium, branch row-192-build, d8f6466 plus 4782e76. Risk: standard (status words only). Review: builder evidence plus the coordinator's check of every changed assertion; no independent auditor. Finished states: 4 disagreements -> 0; false 'Ready for review' -> 0. test-weakening.py: none (coordinator). Coordinator read all 12 changed assertions: each is a one-to-one swap of .ready or "Ready for review" for .finished or "Finished" on a finished job with no check; none deleted. Later: canMarkDone (9a7c9b5) for the thread bar and the swipe.
