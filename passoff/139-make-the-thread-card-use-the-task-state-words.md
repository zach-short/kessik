# 139. Make the thread card use the same state words as the task list

> **Claimed `IN FLIGHT` 2026-12-11.**

*Opened 2026-12-11 by the Kessik coordinator session, from open question 1 of item 137's close-out.*

**Model: Mechanical (Sonnet 5.5). Lane CE. Waits on nothing. UI row: lands on its gates, no audit.**

## Why this exists

Item 137 made the task line, the thread pill and the badge read one state (`TaskLook` in `Kessik/Features/Assistant/TaskLine.swift`). The thread card still takes its words from `JobLook` in `Kessik/Features/Assistant/HandoffCardView.swift`, so it says "Needs you" where the rest says "Needs input", and "Could not start" where the rest says "Could not finish". After a failed job is opened, the card says "Could not start" while the pill says "Done".

## What is fixed

The card shows the word and tint of the job's `TaskLook` state. `JobLook` keeps only what the card needs that `TaskLook` does not have (for example the icon), or goes away if nothing is left. One test shows the card and the pill give the same word for each state, including a failed job after it was opened.

## Files it owns

Kessik/Features/Assistant/HandoffCardView.swift, KessikTests/TaskUITests.swift

## Hand back

The four Kessik gates as in item 135. Append a close-out section and commit your files by name.

## Close-out, 2026-12-11

The card now draws its own state line from `CardState` (new, in HandoffCardView.swift): the word and tint of `TaskLook`, with `JobLook.symbol` for the icon. Proposed and rejected jobs are not tasks, so they keep the `JobLook` words. A job that ended and has a seen record on this phone reads Done, as the pill does. `JobLook` stays: the stage, the bar and the sheet still use it. The card no longer uses `AgentActivityView`; it draws the state row and the step itself.

Test: `testTheCardSaysTheWordOfTheTaskList` in TaskUITests.swift.

Gates: Kessik scheme exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home passes; check-public clean.

Open questions:
1. The card has no update time, so "opened" means any seen record exists for the job. A job that changed again after the open and ended again would show Done on the card while the list shows Ready for review. Fixing it needs the job's update time on the card (ChatView or the Card model).
2. `JobLook.word` still says "Needs you" and "Could not start" in the job sheet (JobActivitySheet, item 113's file) and in AssistantTests line 372.

## Sign-off, 2026-12-11

Builder: Sonnet 5.5, branch row-139-build. No relay passes. Not audited: UI row, lands on its gates. Landed on main by fast-forward, base unmoved. Open: the card counts any seen record as opened (a job that ends a second time after it was opened reads Done on the card); the job sheet still says "Needs you" and "Could not start" through `AgentActivity.stateLine`, a follow-up after item 113 lands.
