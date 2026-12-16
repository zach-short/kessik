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

## Close-out, 2026-12-15

Branch `row-187-build`. Files changed: Kessik/Features/Assistant/TaskLine.swift, KessikTests/ChatTabTests.swift, UITests/Home/TaskSelectionChallengeTests.swift and this file. ChatView.swift is unchanged: row 161's choice already shows each task's project, worker number and title, and `askLoose` performs the route as given.

**The gap, verified.** `LooseTaskQuestion.match` returned the numbered task whenever the question carried a number and never read the title words. "Is the changelog task 47 done?" reaches the loose route (it matches no `NamedWorkerRequest` form) and opened #47.

**What changed.** A question with a number and title words now goes through `LooseTaskQuestion.numbered`. Each current task is scored by the words it fits, first in its evidence (title, project and the requests behind its cards), then in its title alone, so a word from a request shared by several cards does not settle it. The number opens its task directly when no word fits any task, or when its task scores as high as any other. Otherwise the owner gets row 161's choice: the numbered task plus the tasks the words fit best, sorted by number. With more than 3 in all, the text stays in Chat. A number alone, a number that names no current task, and questions with no number behave as before.

**Proof.** `NumberAgainstTitleTests` in KessikTests/ChatTabTests.swift was committed (0616081) before the router changed: 30 frozen questions (10 conflicts including 2 with typos, 7 agreements, 5 numbers alone, 4 titles alone, 4 typo agreements) and 14 unseen questions. The expected answers are kept apart and only the scorer reads them. The jobs and chat match the `sampleTasks` and `sameTitleTasks` fixtures.

| Set | Router | Wrong opens | Needless choices | Other misses | Time per question |
| --- | --- | --- | --- | --- | --- |
| Frozen 30 | before (main 8943cf5) | 10 | 0 | 0 | 1.5 ms |
| Frozen 30 | after | 0 | 0 | 0 | 2.3 ms |
| Unseen 14 | before | 6 | 0 | 0 | 1.5 ms |
| Unseen 14 | after | 0 | 0 | 0 | 2.5 ms |

Times are simulator wall clock for the whole route, one run each, and include the first call; they are noisy and not a tuning target. The unseen set was run once at baseline to record it and once after the single candidate; it was not used to tune. Mutant: `numbered` changed to always return the numbered task fails 3 of the 4 new tests (10 wrong opens frozen, 6 unseen). The test router `numberFirst` is that same behavior and must score worse than the phone.

The finding test `testFindingNumberAgainstTitleMustNotOpenTheNumber` now expects the choice of kessik #46 and #47, each with its title, and no discussion open. `testNumberThatAgreesWithTheTitleOpensWithoutAsking` checks "Is the changelog task 46 done?" opens #46 directly. No other test was changed.

**Stretch.** Zero needless choices on every agreement case, typos included: met on the frozen and unseen sets after 1 of 6 candidates.

**Left owed.** A number that names an archived or missing task still goes to Chat even when the words name a current task ("did the changelog task 93 land?"); the owner has not ruled on that. With more than 3 tasks in all (for example "Is the kessik task 44 done?", where four kessik tasks fit), the text goes to Chat instead of a choice; no wrong open, but the owner may want a wider list.

**Gates.** `xcodegen generate` ok; `scripts/check-public.sh` clean (personal words file absent, generic half ran); full "Kessik Home" test 575 tests, 0 failures (571 at main plus the 4 new); Kessik build succeeded; "Kessik Home UI" with `-parallel-testing-enabled NO` on TaskSelectionChallengeTests and FixtureSmokeTests 25 tests, 0 failures; `git diff --check` clean.

### Sign-off, 2026-12-16 (owner decision of 2026-12-15 22:47 EST: "Conflicting task identifiers: Present both candidates for selection")
- Builder: Opus 5.5, medium (row-187-build). Auditor: none (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: Kessik Home 575 tests, 0 failures; Kessik build succeeded; UI TaskSelectionChallengeTests and FixtureSmokeTests 25 tests, 0 failures. Frozen 30 questions: wrong opens 10 -> 0, needless choices 0 -> 0; unseen 14: wrong opens 6 -> 0. Mutant (number always wins) fails 3 of 4 new tests.
- Coordinator decisions: an archived or missing number stays in Chat (reversal: offer both); more than 3 fits stays in Chat (reversal: a longer list).
- Not verified: a two-letter typo in a short word does not count as a match; timings are single runs; no independent review.
