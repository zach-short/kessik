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
