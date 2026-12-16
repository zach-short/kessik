# 191. Run the git check when a job ends, and hold the review on a finding

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator, from the follow-ups of item 141 and its Deep review.*

**Model: Default (Opus 5.5). Lane DP. Waits on 128 (it holds ChatView.swift and Shell.swift).**

## Why this exists

Item 141 (cf237f0) added deny rules and a read-only detector, `JobGitGuard`, that lists git metadata a job planted. Nothing calls the detector yet, so after a job the owner gets no warning before running git in that folder. Item 141's case-form probe showed the permission check refuses `.GIT`; whether the sandbox alone refuses it is not established, so the check after the job is the cover for that gap.

## What is fixed

- When a job's work can first be verified (`TaskRules.canVerify(job)`, Kessik/App/Shell.swift near line 1124), Kessik calls `JobGitGuard.check(path: job.path, since: start, link:)` once per job end and posts `JobGitGuard.summary(...)` to the job's chat whenever it returns text, including when the check did not run or did not finish.
- Kessik records a start time for each job it starts (ChatView.swift near line 1693). Take it from a Mac-side time for the job minus two minutes, never the phone clock. Without a start time, pass nil and accept the slower full read.
- A finding holds the job's review step until the owner has looked (owner's decision pending; coordinator's recommendation: hold). If the owner chooses "warn only", the same code shows the warning without the hold.

## Files it owns

Kessik/App/Shell.swift, Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/AssistantTests.swift

## Done when

The Kessik gates are green. Tests: a finished job with planted metadata posts the warning once and holds review; a clean job posts nothing; a check that did not run posts its own warning; a job with no start time still runs the full read. A mutant that skips the call or posts nothing on "did not run" fails a test.

## Close-out, 2026-12-16

What changed and why:
- New `JobGitCheck` (Kessik/Features/Assistant/AssistantModels.swift, end of file). One stored record for each job on this phone (key: `TaskRules.key(path)` + `.gitCheck.<id>`): the start time, the `updatedAt` of the end that was checked, the words shown, and the end the owner looked at. `due(job)` is true once for each end (finished, waiting after `stop`, or failed; not archived) and false on every later refresh of that end. `run(jobs, check:, posted:)` starts the due checks one job at a time in an unstructured main-actor task (the check is awaited SSH I/O, so the UI thread never waits), with an in-flight set so a second view or refresh does not start a second check.
- Start time: ChatView `start` reads `/bin/date +%s` on the admin login just before the tmux start, and on `.started` or `.needsTrust` stores that Mac time less 120 s. The first start is kept (`.alreadyRunning` records nothing, and a second start cannot move the time later). Unparsable or missing: no start, so `JobGitGuard.check` gets nil and reads every file.
- Call sites: Shell's job poll (`checkGit`, beside the README verify) and ChatView `receiveJobs`. Both run only when the link is for the same Mac and login, call `link.ensureConnected()` first, and call `JobGitGuard.check(path:since:link:)`. A failed connect or command is a nil report, which posts JobGitGuard's own "could not check" warning.
- Words: `JobGitGuard.summary(report, folder: JobGitGuard.plain(job.path))`, so finding paths and the folder are both cleaned by `plain`. Shown in the job's chat under its task line as `Text(verbatim:)` (not `Notice`, which reads Markdown), on this phone only: nothing is sent to the worker or the home agent. Before the result comes back, the chat says the folder is being checked.
- Hold: `JobGitCheck.holdsReview = true` (the coordinator's recommendation). While a job's check has not come back, or it warned (findings, incomplete, or did not run), and the owner has not tapped "I have looked" for that end: a tap on the task line in the chat opens nothing and shows the warning at the end of the chat, and a task line the README rules would mark done shows Ready for review. For "warn only", set `holdsReview` to `false`: the same words show and nothing is held.

Measured: baseline on main, 0 callers of `JobGitGuard.check` or `summary` outside JobGitGuard.swift, and no job start time recorded. After: 2 call sites, one check for each end (tests). The real guard runs in 3 tests against planted files: 0.16 s, 0.22 s, 0.07 s.

Tests (KessikTests/AssistantTests.swift, 6 new): planted gitfile and config warn once and hold, three more views run nothing, "I have looked" frees it, a new end checks again and holds again; a clean job posts nothing and a working job is not checked; a check that did not run, and one that did not finish, each post their own warning (with a direction mark and newline in the folder shown as `?`); no start time passes nil and the full read finds the gitfile; the start time is the Mac clock less 120 s and a second start keeps the first; due once per end for finished, stopped, failed, and not for working, a notification wait or archived.

Mutants (each run on AssistantTests, lane 1): skip the call (9 failures), post nothing on "did not run" (1), run on every refresh (6), phone clock in `noteStart` (4), no hold (6), raw folder text (2). 6 of 6 caught.

Gates, lane 1: xcodegen generate ok; scripts/check-public.sh clean (personal words skipped: no Config/personal-words.txt in the worktree); Kessik Home suite 653 tests, 1 skipped, 0 failures, TEST SUCCEEDED; Kessik scheme BUILD SUCCEEDED; git diff --check clean.

Left owed:
- The hold covers only the chat. The other review paths need files this row does not own: Mark done in TaskThreadView.swift (line 52), the Tasks tab's swipe and open (TasksView.swift lines 466, 478, 696, 748, 765; item 192), Home's open (TideHome.swift line 802), TaskDiscussionView.swift line 305, and the auto-done in `TaskRules.reporting` (JobStart.swift). Each needs `JobGitCheck(mac:user:).holds(job)` before it marks the job seen or opens it, and the warning shown there.
- The warning shows only in the job's chat on this phone (under its task line, or at the end of the chat when the hold stops an open). Home and the Tasks tab do not show it.
- The first launch with this build checks every listed ended job that is not archived, one at a time, most without a start time (full reads, up to 12 s each). Owner call if old jobs should be skipped instead.
- A check cut off by the app going to the background reports "could not check" for that end, and is not retried.
- Not unit tested: the two call sites in Shell and ChatView, and the clock read in ChatView `start` (a mutant there passing the phone's time would not fail a test).
- Owner question: hold or warn only (`JobGitCheck.holdsReview`).

## Fix round 1, 2026-12-16

- B1: one gate, `reviewOpens(job)` in ChatView, calls `JobGitCheck.opens(job)`. It runs before every chat entry that opens a job's thread, discussion or activity sheet: `openThread`, `openDiscussion` (reached from `askLoose`, `chooseLoose` and a named task with a question), `openJob` and `openActivity`. A held job opens nothing. The warning and "I have looked" show at the end of the chat, with the line "Look at the git check for task #N below first. Nothing was opened."
- B2: the decisions are now small functions in `JobGitCheck`, tested directly. `reach(mac:chatMac:linkHost:connected:)` decides between ready, another login or Mac, and offline. `toCheck` and `run(_:reach:...)` choose which jobs to check. `opens` is the hold gate. `reporting` keeps a held line at Ready for review. `poll(...)` is the one call that both Shell `checkGit` and ChatView `checkGit` make. A source test, `testGitCheckCallSitesAndEveryChatEntryPassTheGate`, has three checks. Shell's job poll must call `checkGit(jobs, mac: mac)`, and the chat's `receiveJobs` must call `checkGit(fresh)`. Both `checkGit` functions must call `JobGitCheck.poll`. Each of the 4 assignments that open a thread, discussion or activity must sit after `reviewOpens(` in its function.
- N1: archived jobs are checked.
- N2: when the check cannot run from here, the chat says "Kessik cannot check this job from this login" (another Mac or login) or "Kessik will check <folder> ... when it is connected to the Mac" (offline), and the hold stays. While a check is pending, the owner can still tap "I have looked", and the chat adds "If the check later finds something, the review is held again."
- N4: Kessik no longer calls `ensureConnected`. The check runs only while the admin link is already connected; otherwise the end waits for the next poll after the owner reconnects.
- N5: the first-run time is stored for each Mac and login (`firstRun`). A job end before that time (`updatedAt` parsed with `TaskItem.parse`) that was never checked gets one quiet line, "Not checked: this job ended before Kessik checked jobs for git files.", with no hold. The line is not shown again once it has been on screen (`sawQuiet` on appear). That compares a Mac time with the phone's clock: an end within the skew of the upgrade can fall on either side.
- N6: a check that did not run (`missed` 1) is due again once. After a second miss it is not retried.
- N7: the Mac `date` is read after the tmux start, only on `.started` or `.needsTrust`. A failed read stores no start time.

Mutants, round 1 (AssistantTests, lane 1), 7 of 7 caught:

| Mutant | Failures |
| --- | --- |
| Reviewer's A (both call sites removed) | 2 |
| Reviewer's B (openThread gate and done-to-ready override removed) | 2 |
| Discussion gate removed | 1 |
| Run while offline | 4 |
| Skip archived jobs | 1 |
| Check ends before the first run | 4 |
| No retry | 3 |

The first round's six mutants were not rerun. Three of their target lines are unchanged (the call, the summary line, the start write). `due` was rewritten, so the "every refresh" mutant was not re-proven.

Tests: 6 new (65 in AssistantTests).

Gates, lane 1: xcodegen generate ok; scripts/check-public.sh clean; Kessik Home suite 659 tests, 1 skipped, 0 failures, TEST SUCCEEDED; Kessik scheme BUILD SUCCEEDED; git diff --check clean.

Follow-up, N3 (item 141's detector, JobGitGuard.swift, not owned): a `.git` moved into the folder keeps its old ctime and mtime, so a start time hides it. The `fresh` filter needs another signal, for example a full read of names called `.git` whatever their times.

Still owed, from the first close-out: the hold outside the chat (TaskThreadView Mark done, TasksView, TideHome, TaskDiscussionView, `TaskRules.reporting`), and the owner's choice of hold or warn only (`JobGitCheck.holdsReview`).

## Polish, 2026-12-16 (after the verified review of f519713)

- N5, safer rule: the first-run time is replaced by a snapshot. On the first `run` for a Mac, Kessik saves the ended jobs' `id|updatedAt` pairs from that job list. The snapshot is keyed by the Mac's id only, so an edit of its address, jump host or user keeps it. No clock is read. The quiet line ("Not checked: task #N ended before Kessik checked jobs for git files.") applies only to an end in the snapshot that was never checked, and it shows once. Any other end is checked and held as normal, including after a scope edit.
- `reviewOpens` now takes its decision from the pure `JobGitCheck.heldJob(job, checks:)`, tested directly: a held job (pending or warned) returns its id and opens nothing; after "I have looked", a clean check, a nil job or another Mac's chat, it opens. The source test pins the exact guard line in `reviewOpens`.
- Tests: 2 new (`testGitCheckSkipsOnlyEndsInTheFirstRunSnapshotWithOneQuietLine`, `testGitCheckGateOpensNothingForAHeldJob`), which replace the first-run-time test (66 in AssistantTests). The shared test helper starts each store with an empty snapshot (a phone whose first job list had no ended job); the N5 test uses its own store without it.
- Mutants (AssistantTests, lane 1): C1, a condition added to the guard in `reviewOpens` so it never holds (1 failure); C2, the reviewer's mutant C carried into `heldJob` (`job.id < 0`, 2 failures); the phone clock deciding "before" (5 failures); the snapshot keyed by scope (2 failures). 4 of 4 caught.
- Gaps: a discussion opened before the job ended is not checked again at its "Open task". `reviewOpens(nil)`, for a job the phone has not listed yet, opens. That case reaches only the activity sheet from a card.

Sign-off, 2026-12-16. Builder: Opus 5.5 (Default, board tier), effort medium, branch row-191-build: 0f7f861, fix round 1 f519713, polish 37efc89. Independent review (significant risk): Opus 5.5 medium: blocking B1 (openDiscussion bypassed the hold) and B2 (call sites and hold untested) at 0f7f861; verified non-blocking at f519713; N5 snapshot rule and the reviewOpens behaviour test added in 37efc89. Owner's call pending: hold or warn only (JobGitCheck.holdsReview = true, the coordinator's recommendation). Owed: the hold outside the chat (TaskThreadView, TasksView, TideHome, TaskDiscussionView, TaskRules.reporting); N3 (a moved-in .git keeps its old ctime) for JobGitGuard. test-weakening.py: <coordinator fills>.
