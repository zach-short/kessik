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

## Close-out, 2026-12-16

What changed and why:
- One gate outside the chat, `GitHold` (Kessik/Features/Assistant/JobStart.swift, end of file). `GitHold.of(job, checks:, reach:)` asks `JobGitCheck.heldJob` (the chat's gate) and carries the chat's words: the check's warning, or while it runs, the chat's pending line plus `JobGitCheck.lookedNote`. `line` turns a held Ready for review, Finished or Done line into one that needs the owner (no Done, sorts first); `word` gives "Look at the git check"; `canMarkDone`, `markDone` and `opens` refuse while held. Failed and Your turn lines keep their own words.
- `TaskRules.reporting` (the auto-done rule) asks `gitHolds(job)` (`GitHold.of`, so `JobGitCheck.heldJob`) before it closes a verified README test as done; a held one stays Ready for review, as in the chat. TaskRules now keeps its Mac and login for `gitChecks`.
- Before the check's first run on this phone for a Mac (no snapshot yet), `GitHold.of` holds nothing: that run puts every job already ended into the snapshot, which is never checked or held. The full suite showed why: `TaskUITests.testTestGrantCannotAuthorizeAnotherTaskOrClaimAnIdleWorkerPassed` (not owned) expects a verified README job to close as done in a store where no check ever ran, and failed (2 assertions) with the plain `heldJob` rule. The chat's own gate still holds in that short window; this row's screens do not.
- Tasks tab (TasksView.swift): the list, the state word, the swipe Done, the Done action and both opens (row and digest row, now one `open(_:)`) go through the gate. A held row shows the chat's words with "I have looked" under it (`GitHoldNote`, TaskThreadView.swift); a refused open says "Look at the git check for task #N first. Nothing was opened or marked done."
- Task page (TaskThreadView.swift): Mark done goes through `GitHold.markDone`, read again at the tap; while held, the words and "I have looked" replace it.
- Home (TideHome.swift): the lead line is drawn through `GitHold.line`, the summary shows the words, the button reads "I have looked" while held, and "Open task" asks `GitHold.opens`. The Home digest (`HomeFeed.observe`) uses the same line. Home and the task page read the job from `GitHoldJobs`, the newest job list for each Mac (in memory, noted by Shell's poll through `TideFocus.pick` and by the Tasks tab).
- Discussion (TaskDiscussionView.swift): "Open task" checks the hold on the fresh job list it already reads at the tap, so a discussion opened before the job ended is held too (item 191's gap).
- Detector (JobGitGuard.swift, N3): a `.git` is reported, whatever its own times, when its parent folder changed after the start, or when a folder above it (below the top folder) looks moved in: ctime after the start and mtime before it. Still read-only; one `fstat` of each folder the walk already opened; limits unchanged.

Measured. Baseline on main (9aedda6, by reading): 11 paths outside the chat could mark, close, open or draw a held job as ready, 0 gated. Mark done: TaskThreadView.swift:52, TasksView.swift:484/765. Auto-done: JobStart.swift:513 (feeding TasksView:82, TideHome:262 and :297, JobStart:503). Open: TasksView.swift:463 and :705, TideHome.swift:802, TaskDiscussionView.swift:305. Drawn ready: the Tasks row word (TasksView:565), the Tasks digest, Home's lead (TideHome:400, :419) and Home's digest. Target 0 ungated; result 0 (each pinned by a source test and the gate by behaviour tests).
Detector, probe on APFS: a renamed folder gets a new ctime, its contents keep theirs. Moved-in case (evil/.git, sub/deep/a/.git): old rule 0 findings, new rule 2. On ~/Developer/zach-short (508,584 files, start 10 minutes back, busy worktrees): old 4 findings in 6.4 and 7.1 s, new 5 in 8.0 and 7.3 s (the extra one is a worktree's .git whose folder changed). A rule that trusted any changed folder above (tried first) gave 200 findings and an incomplete report on the same tree, so it was not kept.

Tests (KessikTests/TaskLineTests.swift, 4 new, 20 in the file): a held README job, pending then warned, through every path's gate (auto-done, Jobs card, Tasks line, word, swipe, Done, open, Home lead and digest), then freed by "I have looked" with item 192's rule back, and nothing held before the first run; held Failed and Your turn lines keep their words; a source test that each path calls the gate; a real-script test that moves folders holding a `.git` in after the start (premise checked: the moved `.git` and folders keep times before the start), with an untouched nested repo quiet.

Mutants (TaskLineTests and AssistantTests, lane 2, rerun at b948e53), 10 of 10 caught: old ctime rule (1 failure), parent rule only (1), auto-done ungated (5), `GitHold.line` ungated (6), Tasks swipe on `canMarkDone` (1), Tasks open ungated (1), task page Mark done straight to `markSeen` (2), Home open ungated (1), discussion open ungated (1), Home digest ungated (5). Item 141's guard tests and item 192's `canMarkDone` tests pass unchanged.

Left owed:
- Detector gap: a folder moved in and then given a new entry directly inside it, with the `.git` two or more levels below, still passes with a start time (the folder no longer looks moved, and the `.git`'s parent is old). Closing it with "any changed folder above" costs the noise measured above. Owner or reviewer call. Config files (not named `.git`) inside a moved-in folder are still skipped by time; a gitfile pointing at them is reported.
- The chat still draws a held README line as Ready for review (item 191's design; ChatView.swift is item 149's). The page opened from the chat reads the hold from `GitHoldJobs`; before any job list for that Mac was read in this run of the app it reads none, and the chat's own gate covers that open.
- The SwiftUI rows and buttons are covered by the source test, not by a UI test.
- Before the first-ever check run for a Mac on this phone, a job that has ended is drawn without a hold here (that run then puts it in the snapshot, as item 191 decided). The snapshot is kept for each Mac and saved before any check, so this is not a window that opens again on each launch.
- The `Kessik` scheme leaves Kessik/Features/Assistant out, so its build does not compile this change; the Kessik Home suite does.
- Owner question still open from item 191: hold or warn only (`JobGitCheck.holdsReview`). With warn only, `GitHold.of` returns nil and nothing here holds.

Gates, lane 2 (Kessik Gate 2), at b948e53: xcodegen generate ok; scripts/check-public.sh clean (personal words skipped: no Config/personal-words.txt in the worktree); Kessik Home suite 668 tests, 1 skipped, 0 failures, TEST SUCCEEDED (171 s); Kessik scheme BUILD SUCCEEDED; git diff --check clean.

## Polish after the independent review, 2026-12-16

- N1: the Archived tasks list opened a job's activity with no hold check, and the Tasks Archive swipe was not gated, so a held job could be archived and then opened showing Finished with no warning. Now `GitHold.archives` gates the Tasks swipe (`scheduleRemoval`), the Tasks menu and delayed archive (`archiveJob`) and the Jobs list's archive (`setArchived`, a selection with a held job archives nothing). The Jobs and Archived list's open (`tapped`, JobsView.swift) asks `GitHold.opens`; a refused open or archive shows the chat's words verbatim with "I have looked" at the top of the list. The 7-day auto-archive (JobsView.swift, `job-archive` of `due`) takes only jobs marked Done, which a held job cannot be.
- N4: `GitHoldJobs` is keyed by the account (`TaskRules.scope`: Mac, address, jump host and login), so another login's newer job with the same number on the same Mac never stands in on Home or the task page.
- Tests: 1 new (`testHeldJobListIsKeptForEachLogin`, two logins on one Mac), `archives` added to the behaviour test, and the source test pins the Tasks archive, the Jobs open and the Jobs archive. TaskLineTests 21 tests.
- Mutants (TaskLineTests and AssistantTests, lane 2, at 18a1dc6), 4 of 4 caught: Jobs list open ungated (1 failure), Tasks archive ungated (1), Jobs archive ungated (1), job list keyed by the Mac id (1).

Gaps for the owner (detector, not fixed here):
- N2: a folder moved in and then touched (an entry added directly inside it) hides a `.git` two or more levels below it when a start time is given. A check that keeps no state between runs cannot tell that folder from one the job only added files to; the stronger rule floods busy folders (measured above).
- N3: the job folder's own `.git` swapped for one moved in from elsewhere: `own_repo` checks each file's own times (JobGitGuard.swift:211-218), so an old config, hooks or `commondir` inside a moved-in root `.git` are not reported with a start time.

Sign-off, 2026-12-16. Builder: Opus 5.5 (Default, board tier), effort medium, branch row-193-build: f18284a, b948e53, polish 18a1dc6. Independent review (significant risk): Opus 5.5 medium: non-blocking at 140c92e; N1 (archived open and swipe) and N4 (account key) fixed in 18a1dc6. Paths where a held job could be marked done, auto-closed, opened or shown ready outside the chat: 11 -> 0. Open for the owner: N2, N3 (moved-in .git gaps); hold or warn only. test-weakening.py: <coordinator fills>.
