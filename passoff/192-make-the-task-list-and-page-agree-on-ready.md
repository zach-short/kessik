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

Branch row-192-build. NOT LANDABLE YET: 13 existing tests outside this row's files encode the old rule (see "Owed").

**What changed.** One rule, `TaskLook.finishedWord(status:verified:reviewed:)` in TaskLine.swift: finished with a passed readable check and not reviewed says "Ready for review"; finished with none says "Finished"; reviewed says "Done", or "Test passed" when verified. The list (`TaskItem.stateWord`), the Home digest (new `Kind.finished`, summary "n finished") and the page (`JobActivityTarget.stateWord`, `shownWord`) all use it. New `TaskLook.State.finished` (neutral color, ring, rank after ready, in Today). The page no longer depends on "embedded".

**Baseline (main, table of 28 job states, the 14 finished-relevant combos shown by the 28):** list vs page differed in 16 of 28 cases; 4 finished cases differed (list "Ready for review" vs page "Done"/"Test passed"), and 1 more agreed only by saying "Ready for review" with no check (finished, embedded). Digest vs list: 0 differences. Result: 0 of 8 finished cases differ or overstate. The other 12 (approved "Working" vs "Starting", waiting-needs "Needs input" vs "Needs you", failed "Could not finish" vs "Could not start") are the page keeping the card's JobLook words; not part of this item, frozen by `testTheOtherStatesKeepTheirKnownPageWords`.

**Evidence.** TaskLineTests 15/15 pass (3 new). Mutant restoring `finished -> .ready`: 7 failures in the new tests. Full suite: 630 run, 13 failures, all in tests that assert the old rule. Kessik build exit 0, check-public clean, diff --check clean.

**Owed (files this row does not own).** TaskUITests.swift: lines 472, 494, 497, 745-748, 774-782, 876, 1068 (summary now "1 finished"), 2494 (Home state word "ready"); ChatCardTests.swift:504 plus ChatCardView.swift:862 (the "Opening does not accept it" note is only added for `.ready`, so a finished task with no check loses it; add `.finished`). Also failed jobs: list "Could not finish", page "Could not start".
