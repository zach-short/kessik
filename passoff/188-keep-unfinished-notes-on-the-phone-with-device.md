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

## Close-out, 2026-12-15

**Gap checked first.** At main eb11978, `NoteDrafts` was a dictionary in memory ("never written to disk"), so quitting the app lost the draft and any note not yet on the Mac.

**What changed.** `Kessik/Features/Assistant/TasksView.swift`: `NoteDrafts` now reads from and writes to a new `NoteDraftStore`, one JSON file for each account in `Application Support/NoteDrafts/`. The file holds the draft and the titles of notes that have not reached the Mac. Nothing in the file goes anywhere. After a restart, each unsent note comes back as "Not saved yet". The editor does not reopen on its own.
- Protection: `NSFileProtectionComplete` (`.completeFileProtection` on every atomic write, and `.complete` on the folder). That class is the only one that keeps the file unreadable whenever the phone is locked, which is what the owner asked for. The cost: a write attempted while the phone is locked fails, so those words stay in memory for that run only. The page writes only while the owner is typing, which requires an unlocked phone.
- Backups: `isExcludedFromBackup` is set on the folder and again on the file after each write.
- Account: the file name is the Mac's UUID plus a SHA-256 of the whole account (Mac id, address, jump host, user), so no host or user name appears in it. The account is also written inside the file and checked on every read. A file that does not match is never shown and is deleted.
- Deletion: once nothing unsaved is left, the file is removed. That happens on save (when the note reaches the Mac) and on Discard. Removing a Mac deletes its files: `TasksView` calls `NoteDrafts.removeAccounts(keepingMacs:)` when the saved Macs change and when the page first appears.
- Locked phone: a file that cannot be read is not cached and is never replaced by an empty entry (for example, by closing the editor). Once the phone is unlocked, the next read finds the draft.

**Tests** (in `KessikTests/TaskUITests.swift`, class `NoteDraftStoreTests`, 10 tests): survives a restart; an unsent note survives as Not saved yet; deleted on save; deleted on discard; deleted when its Mac is removed; another account (another Mac, another user, the same Mac at another address, no Mac) never reads it, including through a file copied into its place; every write asks for complete protection and an atomic write; backup exclusion on the file and the folder (protection is asserted only where the platform reports it); the store lives in the app's own Application Support; an unreadable file is never overwritten.

**Mutants** (one build, `-only-testing:KessikHomeTests/NoteDraftStoreTests`, 147 s): writing with `[.atomic]` and no protection failed `testEveryWriteAsksForCompleteProtection`. Keeping the file once nothing is unsaved failed `testDeletedOnSave` and `testDeletedOnDiscard`. Both reverted.

**Gates.** xcodegen generate ok; check-public clean; git diff --check clean; Kessik scheme build: BUILD SUCCEEDED (374 s). Kessik Home: 566 tests (556 + 10), 0 failures, 1 skipped, 86 s. Two earlier full runs were stopped by the test host being killed (once mid-suite in ChatRecallTests, once "signal kill before establishing connection"). That looks like a clash on the shared simulator; it did not recur on the third run. NoteDestinationTests, StaleReadTests and OvernightDigestTests pass unchanged.

**Not verified.** A simulator neither enforces nor reports file protection, so nobody has seen it on a phone that the file is unreadable while locked or that it stays out of an iCloud or Finder backup. The next test: on a passcode phone, type a draft, lock it, and confirm that a read from a background task fails; then confirm that a restored backup has no `NoteDrafts` folder.

**Owed / questions.**
- If a Mac is removed while the Tasks page is not built, its file is deleted the next time the page appears, not at the moment of removal. Deleting it at once would need one call in `AppStore.removeMac` (Kessik/Models/Models.swift), which this row does not own.
- If the owner changes a Mac's address or jump host, the old draft is not shown (it belongs to a different account). Its file stays on the phone, still protected and still out of backups, until that Mac is removed. Owner's call whether it should follow the edited Mac instead.
- If the app quits while a note is being sent, that note comes back as Not saved yet. Saving it again could duplicate it on the Mac.

### Sign-off, 2026-12-15 (owner decision of 2026-12-15 22:47 EST: "Unfinished notes: Preserve locally with appropriate device protection")
- Builder: Opus 5.5, medium (row-188-build). Auditor: none (Default rows land on their gates). Relay passes: 0. Turn limit reached once and continued.
- Verdict: Kessik Home 566 tests, 1 skipped, 0 failures (third full run; two earlier runs lost the test host, not a test failure); Kessik build succeeded; check-public clean. Two mutants (no protection; file kept after save) each fail.
- Storage: NSFileProtectionComplete, atomic writes, Application Support/NoteDrafts, one file per account (hashed name), account checked on every read, excluded from backup.
- Coordinator decisions: a draft does not follow an edited Mac address (reversal: key by Mac id alone).
- Open: a removed Mac's draft is deleted at the next Tasks appearance, not at removal (needs Kessik/Models/Models.swift); a quit during a send can bring a note back as "Not saved yet" and a second save could duplicate it.
- Not verified: file protection and backup exclusion on a real phone (a simulator does not enforce them); no independent review.
