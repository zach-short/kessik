# 186. Keep every task list retry read-only

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 from the owner's decision of 2026-12-15 22:47 EST ("Retry: Always read-only"). Row 178 found the defect.

**Model: Default (Opus 5.5). Lane DJ. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

In Kessik/Features/Assistant/JobsView.swift, every successful list read runs `archiveDone` (line 378, called at line 443). It sends `job-archive` for done jobs seen 7 or more days ago. Try again uses the same path, so a retry can write. The owner decided: a retry is always read-only.

## What is fixed

- A retry (Try again, a recovery action from row 178, a pull to refresh after a failure) only reads. It never sends `job-archive` or any other write.
- Decide, and state in the close-out, whether the ordinary first load keeps the automatic archive. Keep it unless the code shows it cannot be told apart from a retry; then report.
- No change to what the list shows.

## Outcome and proof

A test fails when any retry path sends a write. Run it against the current code first (it must fail there), then after the change. Show a mutant that lets a retry archive fails the test. The existing suite passes, including StaleReadTests from row 178.

## Files it owns

Kessik/Features/Assistant/JobsView.swift, KessikTests/JobActivitySheetTests.swift (the test target lists its files in project.yml, which Codex reserves; a new test file would not run)

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh`, `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`, a build of the `Kessik` scheme and `git diff --check`.
