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
