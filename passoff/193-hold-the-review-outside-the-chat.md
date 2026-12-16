# 193. Hold the review outside the chat while a git check warns, and catch a moved-in .git

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator, from item 191's close-out and its independent review.*

**Model: Default (Opus 5.5). Lane DP. Waits on 191.**

## Why this exists

Item 191 (50fcfa0) runs the read-only git check (`JobGitGuard`) once at each job end and holds the job's review in the chat until the owner taps "I have looked". The hold is checked through `JobGitCheck.heldJob(job, checks:)` and `JobGitCheck.holdsReview` (Kessik/Features/Assistant/AssistantModels.swift). Outside the chat nothing holds yet, so the owner can still mark a warned job done, or see it as ready, from other screens.

## What is fixed

1. Every other path that marks a job seen, marks it done or opens its review asks `JobGitCheck.heldJob` first and shows the warning instead: TaskThreadView's Mark done bar (TaskThreadView.swift:52), the Tasks tab swipe and rows (TasksView.swift, the `canMarkDone` call sites from item 192), Home (TideHome.swift near :802), "Open task" in a discussion (TaskDiscussionView.swift:305, which also closes item 191's gap of a discussion opened before the job ended), and the auto-done rule `TaskRules.reporting` (JobStart.swift). Home and the Tasks tab show the same warning words as the chat.
2. N3 from item 191's review: a `.git` folder moved into the job folder keeps its old ctime, so `fresh` is false (JobGitGuard.swift:146, 249) and a check with a start time does not report it. Make the detector report a `.git` entry whose parent folder changed after the start time, whatever the entry's own times. Keep the detector read-only and inside its limits.

## Files it owns

Kessik/Features/Assistant/TaskThreadView.swift, Kessik/Features/Assistant/TasksView.swift, Kessik/Features/Assistant/TideHome.swift, Kessik/Features/Assistant/TaskDiscussionView.swift, Kessik/Features/Assistant/JobStart.swift, Kessik/Features/Assistant/JobGitGuard.swift, KessikTests/TaskLineTests.swift

## Done when

The Kessik gates are green. A held job cannot be marked done or shown as ready from any screen (a test per path through a shared pure gate, and a mutant that drops the gate on one path fails). A moved-in `.git` with an old ctime is reported with a start time (a real-script test like item 141's), and a mutant that restores the old rule fails. Independent review: significant risk.
