# 184. Verify that one tap always reaches the promised place

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik independent checks.

**Model: Mechanical (Sonnet 5.5). Lane DI. Waits on 166.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A button can look perfect and still land me in the previous project.

## What is fixed

Deliver a separate interaction check of a board and two other supported suggestions. Record the destination and observable side effects, including what happens when the target is no longer current. Keep product code untouched.

## Outcome and proof

Compare a stale card, a stale account, a double tap and a valid destination. Check that backing out preserves the starting conversation. Never dispatch real work.

The hard case is independent of the builder. Catch a swapped destination even if the next screen has the expected title and the button label is correct.

Use fresh cases and keep the answers away from the system under test. Demonstrate sensitivity to a plausible failure. Give the denominator and limits of the result. A failed check is a finding. Do not adjust the product or restart a search. If a claimed bound lacks independent support for both its assumptions and calculation, mark it "unproven".

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

UITests/Home/SuggestedActionChallengeTests.swift

## Hand back

Run `xcodegen generate` and `xcodebuild test -scheme "Kessik Home UI" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation -parallel-testing-enabled NO -only-testing:KessikHomeUITests/SuggestedActionChallengeTests`. Confirm the test count. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.
