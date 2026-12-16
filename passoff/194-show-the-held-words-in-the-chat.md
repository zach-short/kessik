# 194. Show the git check's held words on the chat's task line

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator, from item 193's close-out.*

**Model: Mechanical (Sonnet 5.5). Lane DP. Waits on 193.**

## Why this exists

Item 193 (f256076) made every screen outside the chat show a held job as "Look at the git check" through `GitHold.line` and `GitHold.word` (Kessik/Features/Assistant/JobStart.swift:574, 582). The chat's task line still goes through `JobGitCheck.reporting` (Kessik/Features/Assistant/ChatView.swift:735), which keeps a held README job at "Ready for review". The same job then reads differently in the chat and on Home or the Tasks tab.

## What is fixed

The chat's task line for a held job uses the same `GitHold` words and order as the other screens. Item 191's chat gate (`reviewOpens`) and item 128's notice and answer code stay as they are.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, KessikTests/TaskLineTests.swift

## Done when

The Kessik gates are green. A test shows the chat line and the Tasks line give the same word for a held job, a looked-at job and a clean job; a mutant that restores `reporting` alone fails it.

## Close-out, 2026-12-16

Built in bdabf10 (branch row-194-build). The chat's task line now goes through `ChatTaskLine.shape` (ChatView.swift): the README rules, then `GitHold.line` and `GitHold.word`, the same calls the Tasks tab makes, for card lines and for started-notice lines. A held job draws as `HeldTaskLine` (same look as `TaskLine`, heading says "Look at the git check") because `TaskLine` (TaskLine.swift, not owned) takes its word only from `item.stateWord`; a held line has no question, so item 128's Answer is not lost. Item 191's `reviewOpens`, 128's notice and answer code and 149's trace calls and body split are untouched. Item 191's `JobGitCheck.reporting` call stays in front of the shape (AssistantTests.swift:760 pins that source text).

Measured on the old chat formula (`JobGitCheck.reporting` after the README rules) against the Tasks word, over 7 states (README and plain job, each: check running, warned, looked at; plus a clean job): 4 of 7 differed (readme and plain, running and warned). After: 0 of 7. A mutant that restores `reporting` alone in `shape` fails 5 assertions in the two new tests (TaskLineTests testTheChatLineAndTheTasksLineSayOneWord and testTheChatDrawsItsTaskLinesThroughTheHold). Full Kessik Home suite: 671 tests, 1 skipped, 0 failures; Kessik build succeeded.

Owed: no simulator screenshot of the held line was taken; `TaskLine` could take a word override later so `HeldTaskLine` can go.

Sign-off, 2026-12-16. Builder: Sonnet 5.5 (Mechanical, board tier), effort medium, branch row-194-build, bdabf10. Risk: standard (wording on the chat line). Review: builder evidence plus the coordinator's check. test-weakening.py: <coordinator fills>.
