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

## Close-out, 2026-12-15

**What changed.** Added `UITests/Home/TaskSelectionChallengeTests.swift` (14 UI tests, fixture `sampleTasks`, no product, fixture or project change). Each case types a loose question into the real composer and reads the destination from the screen: the discussion header (project and task number), the mini fixture's answer (which carries the job number it was asked about), or the "Which task do you mean?" list (project and worker number per line), else Chat. Every case also asserts no reply, approval, stop/archive, setup or worker-draft control appeared. Expected targets live only in the test file.

**Result (frozen product, 14 cases, about 277 s):** 13 passed, 1 failed.
- Passed: answer without asking (midnight backup -> home-server #44; quoted title; project named correctly -> #48; "task 47" -> kessik #47; "it" after #44 -> #44 again); ambiguity offered, not picked ("add task" -> choose kessik #41 + home-server #43; "mail loop" -> choose #43 + #48, same project, tapping #48 opens exactly #48); wrong digit (74, 4, 470 -> Chat, nothing opened); "it" with no history -> Chat; three quoted-instruction questions -> Chat; swapped project (mail loop log in kessik; list style in kessik) did not open the other project's task.
- FINDING (kept as a plain failing assertion, `testFindingNumberAgainstTitleMustNotOpenTheNumber`): "Is the changelog task 47 done?" opens kessik #47 (release notes) directly. The title words name #46 (changelog); the digit wins and the title is ignored. Expected by this check: not a silent open of #47 (ask or Chat). This expectation is the check's judgement; the owner decides whether it is a defect.
- The two "swapped project" tests are labelled Finding too, but pass.

**Sensitivity.** Temporarily changed `case 2...maxChoices` in `LooseTaskQuestion.best` (TaskLine.swift) to return the first match (`.one(sorted[0])`). Rerun: 14 run, 4 failed (the 3 ambiguity tests, opened kessik #41 and home-server #43 instead of offering both, plus the finding). Restored with `git checkout`; `git diff` shows only the test file and this note.

**Not covered (needed fixture data that does not exist, and this row may not add it):** two tasks with the same title in different projects (the hard case), and a recently archived task. The existing fixtures have no duplicate titles and no archived job; a new fixture in `Kessik/Features/Assistant/Testing/UITestFixtures.swift` is owed to cover them. Without it the hard case is UNPROVEN here. Other limits: one fixture, 14 cases, the fake mini, no real Mac; the Chat fallback is observed only as "no task screen", not as the reply.

**Owed.** Add a fixture with same-title/different-project and archived jobs (outside this row's files); decide on the number-versus-title conflict.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Sonnet 5.5, medium (row-181-build). Auditor: Opus 5.5, medium (row-181-audit, non-blocking; audited because numbers were claimed). Relay passes: 0. Fix rounds: 0.
- Verdict: non-blocking. 14 cases, 13 pass; testFindingNumberAgainstTitleMustNotOpenTheNumber fails by design as a product finding (TaskLine.swift:1262-1265 returns the numbered task without reading the title). Coordinator decisions: the failing assertion lands as is (reversal: XCTExpectFailure or removal once a product row settles digit versus title); same-title and archived cases unproven, blocked by row 147's UITestFixtures.swift.
- Open (non-blocking): the swapped-project cases (:161, :169) assert only "not this one wrong task"; the "Send the reply to the task" check (:256) can never fire (product label is "Send the reply to task N"); a `.chat` result means nothing opened within 9 s, so a very slow simulator could false-pass; the sensitivity mutant is caught by 3 tests, not 4.
- Not verified: the hard same-title case; a real Mac.
