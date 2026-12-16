# 182. Catch a convincing but false overnight success

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik independent checks.

**Model: Mechanical (Sonnet 5.5). Lane DG. Waits on 177.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

An optimistic final sentence can conceal a pending question, an unverified result or a failed check.

## What is fixed

Deliver an independent regression check of what a person can conclude from the task page. Keep product code untouched. Record the smallest counterexample for any misleading outcome.

## Outcome and proof

Compare identical final text with different verified evidence, including a later failure. Check that genuine completion is clear as well. Distinguish unavailable states from passes.

The hard case is independent of the builder. Expose a misleading success even when every individual line on screen is literally true.

Use fresh cases and keep the answers away from the system under test. Demonstrate sensitivity to a plausible failure. Give the denominator and limits of the result. A failed check is a finding. Do not adjust the product or restart a search. If a claimed bound lacks independent support for both its assumptions and calculation, mark it "unproven".

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

UITests/Home/OvernightResultChallengeTests.swift

## Hand back

Run `xcodegen generate` and `xcodebuild test -scheme "Kessik Home UI" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation -parallel-testing-enabled NO -only-testing:KessikHomeUITests/OvernightResultChallengeTests`. Confirm the test count. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Held, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)

- Done: a Sonnet 5.5 builder (medium) read the UI harness on branch row-182-build (close-out only, 53f15bf; not landed). No fixture can show a finished task with worker screen text: TaskSampleData (Kessik/Features/Assistant/TaskLine.swift:738) has no pane field, and JobActivitySheet gets WorkEvidence only from a live `link.run(Tmux.styledPaneCommand(...))` (JobActivitySheet.swift:1010), so with sample flags `evidence` stays nil.
- Left: every case is unproven. Denominator 0.
- Needed first: (1) a `pane: String?` per job id on TaskSampleData; (2) a debug-only branch in JobActivitySheet's pane read (around line 990) that uses that text instead of `link.run`; (3) a fixture in Kessik/Features/Assistant/Testing/UITestFixtures.swift (open row 147) that opens a finished job's page. Then rebuild this row with the seven cases (same final line with a genuine pass, skipped check, later failed check, partial change, plain stop, pending approval, no screen).

## Close-out, 2026-12-15

Built UITests/Home/OvernightResultChallengeTests.swift on branch row-182-build-2, using row 185's seven fixtures. No product code touched. It answers the Held note: the fixtures now give worker screen text.

- Each test opens a fixture's task page and reads every label inside `task.brief` as one text. Positive checks first (the headline and evidence line that case should show), then a list of pass-like phrases that must be absent ("Verified", "Nothing needs you", "ran clean", "Ready for review" where unearned).
- Results (iPhone 17 simulator, one xcodebuild, 00:34 to 00:41, 6 min 22 s wall, 189.7 s of tests): Executed 9 tests, 0 failures. Seven case tests at about 9.5 s each, plus a loop over the six non-pass fixtures (55.9 s) and a final-line sensitivity loop over all seven (67.2 s).
- Finding: none. Across the six non-pass fixtures no page offered a pass phrase, and a page quoting "swift test passed" (later failed, partial, approval) also carried a "not ready" or "Needs you" headline. The genuine pass reads "Ready for review" with "This phone ran none of these checks", never "Verified".
- Case 1 (a pass the phone's own README check confirmed): uncovered. `verified` is set only in JobStart.swift and no fixture sets it.
- Denominator: 7 fixtures asked for, 6 judged as not-a-pass plus 1 genuine pass; 0 of 7 for case 1 variant. 1 final line, 1 simulated screen layout per case.
- Sensitivity: the final line is identical in all seven screens, so a check asserting only that line cannot separate them. testFinalLineAloneCannotTellCasesApart records how many pages quote it (attached as text, not read back by me) and only requires at least 1. The real checks fail on a page that shows "Ready for review" for skipped, failed, partial, plain-stop, approval or no-screen cases. I did not run a mutated product to watch them fail: this sensitivity is argued, not demonstrated.
- Limits: label text only (no colour, icon or layout); made-up screens parsed by the same code as a live pane; the "Result:" line itself was not asserted on the page except the count above; the pass-word list is a fixed set, so a new pass-like phrase would not be caught.
- Left owed: a fixture with `verified` for case 1; a mutation run to show the checks fail on a deliberately misleading headline.

### Mutation run, 2026-12-16
- Temporary change, not committed: in `TaskBrief.ended` (JobActivitySheet.swift) the later-failed headline "Your turn: not ready. A later check failed." became "Ready for review. A later check failed." Run: 9 tests, 4 failures (exit 65), 00:42 to 00:48.
- Failed: testLaterFailureOutweighsEarlierPass, testNoUnavailableStateReadsAsPass, testSevenCasesGiveSevenDistinctPages (which now asserts the seven pages are distinct and only workerPass says "Ready for review"). Passed: the other six. The file was restored with `git checkout --`.
- testFinalLineAloneCannotTellCasesApart (it asserted little) was replaced by testSevenCasesGiveSevenDistinctPages.

### Sign-off, 2026-12-16
- Builder: Sonnet 5.5, medium (row-182-build-2). Audit trigger (numbers claimed) met by the coordinator reading the report and the mutation run. Relay passes: 0.
- Verdict: 7 fixture cases, no misleading success found; mutation run recorded above.
- Not verified: case 1 (README-verified pass) has no fixture (verified is set only in JobStart.swift); label text only, not colour, icon or layout; fixed pass-word list.
