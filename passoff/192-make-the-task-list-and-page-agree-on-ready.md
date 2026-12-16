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
