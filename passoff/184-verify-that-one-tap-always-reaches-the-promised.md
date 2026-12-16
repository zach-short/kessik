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

## Held, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)

- Done: a Sonnet 5.5 builder (medium) probed the UI harness on branch row-184-build (close-out only, c8e88b3; not landed). Seven fixtures (sampleTasks, shortChat, longChat, lateReply, connectedAssistant, emptyChat, liveChatTask) draw no element with an id starting `chat.suggestion`. Sample mode adds no assistant reply after a send, reads no jobs under an account and has no drafts read, so row 166's suggestion buttons cannot appear.
- Left: every case is unproven (valid destination, stale card, stale account, double tap, back-out, swapped destination, the sensitivity proof). Denominator 0.
- Needed first: a fixture in Kessik/Features/Assistant/Testing/UITestFixtures.swift (open row 147 owns it) with a chat whose last message is an assistant reply such as "Check task 42, then open the project kessik, and review the drafts", jobs read under an account, a drafts list and a repo list, and a way to change the account or remove the target after the reply. Then rebuild this row.

## Close-out, 2026-12-15

- Changed: added UITests/Home/SuggestedActionChallengeTests.swift (6 tests, UI only, product code untouched). It uses row 185's `chatSuggestions` and `chatSuggestionDrafts` fixtures and answers the Held note above.
- Result: `xcodebuild test -scheme "Kessik Home UI" ... -only-testing:KessikHomeUITests/SuggestedActionChallengeTests` gave "Executed 6 tests, with 0 failures", about 80 s of test time. `git diff --check` clean. No failed check, so no product finding.
- Cases run (6): task 91 opens the task page (`task.brief`, title "Tidy the settings page", project sample-app) and Back returns to the same chat with all three buttons; project sample-app opens the Tasks tab filtered to sample-app with no sample-site, and the Chat tab returns to the conversation; draft 12 and the drafts button each open "Shadow drafts" whose back button names the starting chat, and Back returns; a double tap on the task button opens one page and one Back returns; nothing sent, approved, stopped or replied to appeared on any page.
- Sensitivity: one test taps the project button and shows that a "the chat's buttons went away" check passes while the task check fails, so a swapped destination with a plausible page is rejected.
- Not run (denominator 0 of 3): stale card, stale account, target removed after the reply. A send in sample mode is refused ("Choose a Mac first.", text stays in the composer), no fixture changes the account or drops a target, so the reply can never stop being last. A first version of the stale test failed only because that premise was false; it was removed.
- Limits: draft 12 and the drafts list land on the same page, and in sample mode it cannot load its list, so which draft is open is not observable. One job and one account, so one task swapped for another cannot be told apart, only a swap across kinds.
- Owed: a fixture that can add a message after the reply, switch account and remove a job or draft (Kessik/Features/Assistant/Testing/UITestFixtures.swift), then the three stale cases and a draft-specific destination check.

### Sign-off, 2026-12-16
- Builder: Sonnet 5.5, medium (row-184-build-2). Audit trigger (numbers claimed) met by the coordinator reading the report. Relay passes: 0.
- Verdict: 6 UI tests, 0 failures: task, project, draft and drafts destinations, back-out, double tap; a swapped destination across kinds is rejected where a "page opened" check would pass.
- Not verified (0 of 3 run): stale card, stale account, target removed after the reply; they need a fixture that adds a message, switches account and removes a job or draft (UITestFixtures.swift). Draft 12 and the drafts list land on the same page, so the right draft is not observable (single-draft route is a follow-up from row 166).
