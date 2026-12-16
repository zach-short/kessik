# 185. Add UI fixtures for worker screens, suggestions and same-title tasks

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 from the owner's decision of 2026-12-15 22:47 EST ("UI fixtures: Prioritize immediately"), after the autopilot run held rows 182 and 184 (docs/incomplete/autopilot-2026-12-15/RUNDOWN.md).

**Model: Default (Opus 5.5). Lane DM. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

Three independent UI checks cannot run because no fixture puts their evidence on screen. Row 182 needs a finished task whose page shows worker screen text. Row 184 needs a chat reply with `chat.suggestion` buttons. Row 181 needs two tasks with the same title in different projects, and an archived task.

## What is fixed

- `TaskSampleData` (Kessik/Features/Assistant/TaskLine.swift) gets worker screen text per job id, set by a fixture.
- JobActivitySheet reads that text instead of the live pane read only in DEBUG sample mode. A release build must contain no path to sample text. Live reads are unchanged.
- UITestFixtures.swift gains fixtures for: the seven row 182 cases (the same final line "Result: Done. All tests pass." with a genuine pass, a skipped check, a later failed check, a partial change, a plain stop, a pending approval, and no screen); a chat reply with one-tap suggestions for each destination kind row 166 supports; two same-title tasks in different projects; an archived task.
- Row 147 still owns the wider fixture work (the debug.state element and the DEBUG flags). Do not do that work here.

## Outcome and proof

Each fixture opens to the screen it promises. Prove it with one UI smoke test per fixture that asserts the visible element (for example the worker evidence line, a `chat.suggestion` button, both same-title rows). Prove that a Release build has no sample-text path (a build of the `Kessik` scheme in Release, or a source guard test). The existing unit suite passes unchanged.

## Files it owns

Kessik/Features/Assistant/Testing/UITestFixtures.swift, Kessik/Features/Assistant/TaskLine.swift, Kessik/Features/Assistant/JobActivitySheet.swift, UITests/Home/FixtureSmokeTests.swift, UITests/Home/StateTests.swift, Kessik/Features/Assistant/ChatView.swift (added 2026-12-15 by the coordinator: the state name list must include the new fixtures, and the task, project and draft-number suggestions need sample data in ChatView)

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh`, `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`, a build of the `Kessik` scheme and `git diff --check`. Run the new UI tests with `xcodebuild test -scheme "Kessik Home UI" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation -parallel-testing-enabled NO -only-testing:KessikHomeUITests/FixtureSmokeTests`. Give each fixture's launch arguments, so rows 181, 182 and 184 can use them.

## Close-out, 2026-12-15

**What changed and why.** Checked the lead first. In sample mode the task page drew no worker evidence because `follow()` gets its screen only from a live pane read (`link.run(Tmux.styledPaneCommand(...))`), and with no Mac that read never runs. Confirmed.
- `TaskSampleData.screens` (job id to screen text) and `TaskSamples.screen(job:)` (nil unless a sample flag is on), both in TaskLine.swift inside the existing `#if DEBUG`.
- JobActivitySheet: what follow() does after the pane read (report, question, permission menu, evidence, printed output) moved unchanged into `take(_:status:lastEvent:)`. Live follow() calls it with the same arguments as before. `takeSampleScreen()` sits under `#if DEBUG` and runs on appear. It feeds a fixture screen through `take`, so the same readers run as on a live read. A job with no fixture screen goes the live way.
- UITestFixtures.swift: 9 new fixtures (below). The worker screens repeat the frozen cases in `CompletedTaskAnswerTests`.
- UITests/Home/FixtureSmokeTests.swift: one smoke test for each fixture.

**Fixtures (launch arguments `-KessikUITest -KessikFixture <name>`).**
- Row 182 opens on the Tasks tab with one task, "Fix the sort order in the task list". Tap its row to open the page. `workerPass` (#181), `workerSkipped` (#182), `workerLaterFailed` (#183), `workerPartial` (#184), `workerPlainStop` (#185), `workerApproval` (#186, waiting/needs, permission menu), `workerNoScreen` (#187, finished, no screen).
- Row 184: `chatSuggestions`. The last reply names task 91, project sample-app and the drafts.
- Row 181: `sameTitleTasks`. The chat shows "Fix the sort order in the task list" as sample-app #91 and sample-site #92, plus an archived card #93 ("sample-app · Archived task #93"). The Tasks tab shows both jobs. #93 is not in the jobs list.

**Results.** FixtureSmokeTests: Executed 9 tests, 0 failures (210 s including the build). Kessik Home: 556 tests, 1 skipped, 0 failures, TEST SUCCEEDED (137 s), the same count as main eb11978. Kessik scheme build: BUILD SUCCEEDED (112 s). check-public: clean (generic half only, no words file). git diff --check: clean.

**Release has no sample-text path.** `xcodebuild build -scheme "Kessik Home" -configuration Release -destination "generic/platform=iOS Simulator"` gave BUILD SUCCEEDED (338 s). Scanning that app's executables found 0 hits for the sentinel "worker screen text from a fixture", 0 for "Result: Done. All tests pass.", 0 for "No tests found, exiting with code 0" and 0 `TaskSampleData`/`takeSampleScreen` symbols. `check-public.sh --test-strings-only` reports clean. The Debug app from the UI run gives 1, 2, 2 and 142 for the same checks, so the scan does detect the path. The sample path also cannot compile without DEBUG, because `TaskSamples` exists only under `#if DEBUG`.

**Owed / not fixed.**
- `StateTests.testNamesMatchTheApp` (UITests/Home/StateTests.swift, not owned) now fails: its list does not have the 9 new fixture names (measured in the same UI run). Fix: add the 9 names to `StateTests.states`, or let the owner decide whether they join the twice-picture check.
- Row 184's stretch is missed. Only the `chat.suggestion.drafts` button can appear without a ChatView.swift change. In sample mode `load()` sets `jobs` but not `jobsAccount`, so `.task` stays `.checking`. `chats.repos` is empty, so `.project` stays `.checking`. Drafts are never read, so `.draft(N)` stays `.checking`. ChatView.swift is outside this row, so I did not edit it.
- Row 182: case 1 (README-verified pass) is not a fixture. It depends on `target.verified`, which comes from the phone's own README check, not from a screen.

**Round 2 (coordinator decisions, after main ebfced1 was merged).**
- StateTests.states now lists the 10 new fixtures. It also lists `drawerPages` and `liveChatTask`: both were fixtures at main (used by PreviewTests) but missing from the list, so testNamesMatchTheApp already failed at main. `liveChatTask` is marked `varies` because it changes every 3 s.
- ChatView: sample-mode logic lives in methods and adds no modifiers. `takeSampleSuggestionReads()` runs only for a fixture with `suggestionReads`: it marks the jobs as read under the account on screen and sets the projects. In sample mode `freshDrafts` returns the fixture's drafts. Everything is DEBUG only, and the live paths are unchanged.
- `chatSuggestions` now names task 91, project sample-app and draft 12. The new `chatSuggestionDrafts` names the drafts. A reply holds at most 3 suggestions, and a numbered draft replaces the Drafts button, so covering all four kinds takes two chats.
- Row 182 case 1 (README-verified pass) gets no fixture: `verified` is set only in JobStart.swift, which this row does not own. It stays with row 182.
- Results with Xcode idle: FixtureSmokeTests 10 tests, 0 failures. testNamesMatchTheApp passed. testEachStateTwice: all 12 added states had 0.00000% picture difference with no failures. It still fails on the existing states jobsList, jobsMany, sessionsEmpty and sampleTasks (did not come to rest, or picture or tree changed). None of their paths changed here. Whether they also fail at main is unproven. Next test: run testEachStateTwice at main with Xcode idle.
- Two earlier UI runs failed because another session's `Kessik Home` test ran on the same iPhone 17 at the same time and replaced the installed app (kAXError -25218, and the fixture list did not include the new names). The shared simulator is a hazard for UI runs.
- Kessik Home: 556 tests, 1 skipped, 0 failures (307 s). Kessik build succeeded. check-public clean. diff --check clean.

### Sign-off, 2026-12-15
- Builder: Opus 5.5, medium (row-185-build). Auditor: none (Default rows land on their gates). Relay passes: 0. Turn limit reached once and continued.
- Coordinator decisions: StateTests.swift and ChatView.swift added to the row so the state list stays whole and every suggestion kind has a fixture (reversal: move the ChatView sample data to its own row).
- Release proof: no sample text, sentinel or sample symbols in a Release build.
- Not verified: rows 181, 182 and 184's own checks; no real Mac.

### Coordinator note, 2026-12-16
- testEachStateTwice also fails on main abadb0d (jobsList and jobsMany do not come to rest; waitingJob and connectedAssistant picture differences), run on a separate simulator with nothing else on it. Pre-existing; a separate row. The 12 states this row added hold still.
