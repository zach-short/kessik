# 188. Keep unfinished notes on the phone with device protection

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 from the owner's decision of 2026-12-15 22:47 EST ("Unfinished notes: Preserve locally with appropriate device protection"). Row 173 kept drafts in memory only.

**Model: Default (Opus 5.5). Lane DL. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

Row 173 keeps an unfinished note through Cancel and a failed save, but quitting the app loses it.

## What is fixed

- An unfinished note survives quitting the app and a restart.
- It is stored only on this phone, for its own account, with file protection that keeps it unreadable while the phone is locked, and it is excluded from backups.
- It is deleted when the note is saved, when the owner discards it, and when its account is removed from the phone. Another account never sees it.
- Nothing about the note leaves the phone until the owner saves it.

## Outcome and proof

Tests for: survive a relaunch; deleted on save, discard and account removal; another account never reads it; the protection and backup attributes are set on the stored file. Show that a mutant which stores with no protection, or keeps the draft after save, fails a test. The existing NoteDestinationTests pass unchanged.

## Files it owns

Kessik/Features/Assistant/TasksView.swift, KessikTests/TaskUITests.swift (the test target lists its files in project.yml, which Codex reserves; a new test file would not run)

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh`, `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`, a build of the `Kessik` scheme and `git diff --check`.
