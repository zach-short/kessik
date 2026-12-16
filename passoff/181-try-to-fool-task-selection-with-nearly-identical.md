# 181. Try to fool task selection with nearly identical requests

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik independent checks.

**Model: Mechanical (Sonnet 5.5). Lane DF. Waits on 161.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A fast, confident answer about the wrong worker is worse than a short question.

## What is fixed

Deliver a repeatable independent check of task selection. Keep product code untouched. Report the actual destination, ambiguity handling and whether a lookup changed state.

## Outcome and proof

Compare messages with swapped projects, one wrong digit, quoted instructions and a recently archived task. Include a case where the assistant should answer without asking. Keep the correct targets hidden from Chat.

The hard case is independent of the builder. Catch a wrong destination even when both tasks have the same title and the visible response sounds correct.

Use fresh cases and keep the answers away from the system under test. Demonstrate sensitivity to a plausible failure. Give the denominator and limits of the result. A failed check is a finding. Do not adjust the product or restart a search. If a claimed bound lacks independent support for both its assumptions and calculation, mark it "unproven".

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

UITests/Home/TaskSelectionChallengeTests.swift

## Hand back

Run `xcodegen generate` and `xcodebuild test -scheme "Kessik Home UI" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation -parallel-testing-enabled NO -only-testing:KessikHomeUITests/TaskSelectionChallengeTests`. Confirm the test count. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.
