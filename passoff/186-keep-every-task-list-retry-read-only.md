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

## Close-out, 2026-12-15

**What changed and why.** Every successful Tasks list read ran the 7-day archive (`job-archive`), so Try again, a recovery option or a pull to refresh could write. In `Kessik/Features/Assistant/JobsView.swift`:

- `load` now takes a `JobsReadCause` (`appear`, `retry`, `refresh`, `afterAction`) with no default, so every read says what started it.
  - `.task` is `appear`.
  - The Tasks page's reload (TasksView uses it for Try again, the recovery options and pull to refresh) and the archive list's Try again are `retry`.
  - The archive list's pull to refresh and the list fixture's second read are `refresh`.
  - A test job started, the terminal closed, a failed archive and an Undo are `afterAction`.
- `load` notes `afterFailure` (a failure was showing) before it clears the failure.
- The archive moved into `JobsAutoArchive.run`, which archives only when `allowed(cause, afterFailure:)` is `cause == .appear && !afterFailure`. A read that may not archive also changes none of the phone's seen records.

**What is now fixed.** Every retry, refresh and reload only reads. The read itself sends only `jobs`, `archived-jobs` and `tasks`. What the list shows is unchanged.

**Decision (the coordinator approved it).** The ordinary first load keeps the automatic archive: only the page's appearance with no failed read before it archives. A pull to refresh with no failure before it is read-only too, and the archive waits for the next appearance. To reverse this, allow `.refresh` with no prior failure to archive.

**Proof.** The tests are in `KessikTests/JobActivitySheetTests.swift`, class `ReadOnlyRetryTests`. They could not go in their own file, because the test target lists its files in project.yml.

- `testEveryRetrySendsNoWrite`: every cause, after a success and after a failure.
- `testTheFirstLoadStillArchives`.
- `testARetryChangesNoSeenRecord`.
- Stretch, which reads JobsView's source:
  - `testEveryReadEntryPointNamesItsCause`: every `load` names a cause, none is passed as a bare function, and `.appear` appears only once, in `.task`.
  - `testTheReadSendsNoOtherWrite`.

Results (the two `-only-testing` runs used `KessikHomeTests/JobActivitySheetTests` and `KessikHomeTests/ReadOnlyRetryTests`):

- **Base.** The true base cannot compile these tests, since the archive was private in the view. So the red run used the same extraction with `allowed` returning `true`, which keeps the base behaviour: 11 tests, 3 failures, exit 65, 66 s. Every cause except a first load with no failure before it sent `job-archive` for job 1.
- **After the fix:** 11 tests, 0 failures, exit 0, 205 s.
- **Mutants:** in one run (5 tests, 4 failures, exit 65, 139 s), with each mutant caught by a different test:
  - Gate `cause != .afterAction && !afterFailure` (lets retry and refresh archive): failed `testEveryRetrySendsNoWrite` and `testARetryChangesNoSeenRecord`.
  - The archive list's pull to refresh changed to read as `.appear`: failed `testEveryReadEntryPointNamesItsCause`.
- **Full Kessik Home suite:** 561 tests (556 at eb11978 plus these 5), 0 failures, 1 skipped (`BridgeTests.testWriteFixtureForTheBridgeVerifier`, skipped before this change too). StaleReadTests passed. Exit 0, 158 s.

**Questions answered.** A retry can be told apart from the first load, so the first load keeps the archive.

**Left owed.** No check on a device or simulator that a real Try again sends no `job-archive`; the proof is the unit seam plus the source scan of every entry point. The source scan reads JobsView with fixed patterns, so a write added in another file that JobsView calls would need its own test.

### Sign-off, 2026-12-15 (owner decision of 2026-12-15 22:47 EST: "Retry: Always read-only")
- Builder: Opus 5.5, medium (row-186-build). Auditor: none (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: Kessik Home 561 tests, 1 skipped, 0 failures; Kessik build succeeded; check-public clean; red run 3 failures, green 0, mutants caught by 3 tests.
- Coordinator decisions: tests placed in KessikTests/JobActivitySheetTests.swift because project.yml lists test files and Codex reserves it; only a page appearance with no prior failure archives, and pull to refresh is read-only (reversal: let a refresh with no prior failure archive).
- Not verified: no tap in a simulator or on a device; the red run used the extraction, not the true base; the source scan reads JobsView only.
