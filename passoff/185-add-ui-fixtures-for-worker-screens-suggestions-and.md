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
