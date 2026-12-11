# 137. Mark a task done when the owner has seen its result, and keep done tasks out of Today

> **Claimed `IN FLIGHT` 2026-12-11.**

*Opened 2026-12-11, from the owner's message of that day: "we need to decide business rules on when a task is done", with a changelog job that showed "Ready for review" in the list and "Done" in its thread.*

**Model: Default (Opus 5.5). Lane CC. Waits on nothing. UI row: lands on its gates, no audit.**

## Who you are and what to read first

You pick up item 137 on the Kessik board. Read: this file; `Kessik/Features/Assistant/TaskLine.swift` (`TaskLook`, `TaskScope.includes`, `TaskSeenStore`); `Kessik/Features/Assistant/TasksView.swift`; `Kessik/Features/Assistant/TaskThreadView.swift`; `Kessik/Features/Assistant/HandoffCardView.swift` (`JobLook`); `KessikTests/TaskUITests.swift`.

Rules: own worktree; no em dashes, no contractions, no emojis, straight quotes; public repo; stage files by name; no Co-Authored-By trailer.

## Why this exists

A finished task that stays in Today is clutter. The owner needs to see a result once, then not again.

## What is fixed (decided by the coordinator on the owner's behalf, 2026-12-11; reversal: revert this item's commit)

1. **Ready for review**: a job ended (status done) and the owner has not opened its thread since it ended (`TaskSeenStore`, seen at or after `updatedAt`).
2. **Done**: the owner opened the thread after the job ended, or marked it done. A failed job stays Failed until the owner opens it, then it is Done too.
3. **Today** shows Working, Needs input, Your turn and Ready for review, on any day, because each one needs the owner. It does not show Done.
4. **All** shows Done tasks last, in one collapsed "Done" group.
5. A Done job is archived on the mini 7 days after it was seen, with the existing archive verb.
6. One word everywhere: the task line, the thread pill, the thread card and the badge use the same state. The thread must never say Done while the list says Ready for review.
7. A swipe on a Ready for review line marks it Done without opening it.

## Do these, in order

1. Add the seen state to `TaskItem` (from `TaskSeenStore`) and derive Ready for review and Done from it.
2. Change `TaskScope.includes` and the group order as above.
3. Make the thread pill and card read the same state.
4. Add the swipe and the 7-day archive.
5. Tests for each rule above, with the sample jobs.

## Ask before building

Nothing.

## Not in scope, whoever asks

Notes (the owner's own tasks keep their done check), the Jobs page, the mini's job states.

## Hand back

The four Kessik gates as in item 135. Append a close-out section and commit your files by name.
