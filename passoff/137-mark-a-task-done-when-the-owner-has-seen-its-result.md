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

## Close-out, 2026-12-11

**What changed and why.** A finished job now has two states, so a result is seen once and then leaves Today.

- `TaskLine.swift`: `TaskLook` has a new `done` state ("Done", quiet color, a check ring, last in a group, no chat word). `TaskItem` has `seenUpdate` and `seen(_:)` / `seen(mac:)`, which read `TaskSeenStore`. A job that ended (finished or failed) is Done when the update time seen is at or after its `updatedAt`. `opened` is the item as its open thread draws it: an ended job is Done. `TaskScope.today` keeps Working, Needs input, Your turn, Ready for review and Could not finish on any day, and never shows Done. `TaskGroup.make` puts the Done jobs last, in one "Done" group. `TaskSeenStore` has `markSeen` (the swipe), a seen clock (`taskSeenAt`), `archiveDue` (7 days) and `forget`. `TaskThreadTarget.open` returns the opened item. The chat `TaskLine` reads the seen record, so a failed job the owner opened says no word there. The samples add one Done finished job and one Done failed job, plus `-KessikSampleDone` (closes the repo groups and opens Done, for screenshots).
- `TasksView.swift`: rows read the seen record. A trailing swipe on a Ready for review row marks it Done. The Done group starts closed. After each jobs load, Done jobs seen 7 or more days ago are archived with `job-archive`; a failure stays quiet and the next load tries again.
- `TaskThreadView.swift`: the pill reads `target.item.opened`, so it says Done for an ended job, as the list does from that open on.
- `TaskUITests.swift`: one test per rule (1 to 7) plus the samples; the old "finished yesterday is not in Today" check now says it is.

**What is fixed.** Rules 1 to 5 and 7 as written. Rule 6 for the task line, the list row, the thread pill and the badge (the badge counts Needs input only and did not change). For a finished job the thread card also says Done.

**Questions answered.**
- A failed job that is not opened yet stays in Today on any day: it needs the owner, like Ready for review.
- A job with a seen record but no update time (a chat card with no jobs list entry) is not counted Done in the list.
- A Done job seen before this change has no seen time; its 7 days start at the first load after this lands.
- A new change after an open (a later `updatedAt`) makes the job Ready for review again.

**What is left owed.**
- The thread card words come from `JobLook` in `HandoffCardView.swift`, read only for this row. They differ from the task words: "Needs you" against "Needs input", and "Could not start" against "Could not finish" or Done. A follow-up row that owns `HandoffCardView.swift` or `AgentActivityView.swift` should make the card read `TaskLook`.
- The seen record is per phone. A job opened on another device stays Ready for review here.

## Sign-off, 2026-12-11

Builder: Opus 5.5, branch row-137-build. No relay passes. Not audited: UI row, lands on its gates. Open: the one-word rule is not met in the thread card (JobLook in HandoffCardView.swift says Needs you and Could not start); a new row owns that. A failed unopened job stays in Today (coordinator keeps this reading of rule 3).
