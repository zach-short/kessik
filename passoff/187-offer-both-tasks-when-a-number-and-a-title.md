# 187. Offer both tasks when a number and a title disagree

> **Claimed `IN FLIGHT` 2026-12-16.**

Opened 2026-12-15 from the owner's decision of 2026-12-15 22:47 EST ("Conflicting task identifiers: Present both candidates for selection"). Row 181 found the defect.

**Model: Default (Opus 5.5). Lane DK. Waits on 185.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

"Is the changelog task 47 done?" opens kessik #47, though the title words point to #46. The failing test `testFindingNumberAgainstTitleMustNotOpenTheNumber` in UITests/Home/TaskSelectionChallengeTests.swift records it.

## What is fixed

- When a task number and the title words point to different tasks, Kessik opens neither. It offers both as a choice, with the number and the title of each, using row 161's choice.
- A number that agrees with the words, or a number with no title words, still opens directly.
- Change the finding test so it expects the choice. Do not weaken any other test.

## Outcome and proof

Freeze a set of questions before editing: conflicts, agreements, numbers alone, titles alone, typos. Measure wrong opens and needless choices before and after. Wrong opens on conflicts must reach 0. Needless choices on agreements must not rise. Use unseen questions for any general claim. Show a mutant that prefers the number fails.

## Files it owns

Kessik/Features/Assistant/TaskLine.swift, Kessik/Features/Assistant/ChatView.swift, UITests/Home/TaskSelectionChallengeTests.swift, KessikTests/ChatTabTests.swift (the unit test target lists its files in project.yml, which Codex reserves; a new test file would not run)

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh`, `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`, a build of the `Kessik` scheme and `git diff --check`. Run `-only-testing:KessikHomeUITests/TaskSelectionChallengeTests` on the "Kessik Home UI" scheme with `-parallel-testing-enabled NO`.
