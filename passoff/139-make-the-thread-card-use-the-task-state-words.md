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
