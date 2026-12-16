# 172. Make task conversations survive a bad connection

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DB. Waits on 167.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

The train enters a tunnel after I ask a task question. When service returns, the worker has moved on and I have opened a different task.

## What is fixed

I can tell what arrived, what is still uncertain and what changed. Keep my question recoverable without duplicate effects. Never reuse evidence in another task or account. Preserve the current transport and receipt rules.

## Outcome and proof

Measure lost questions, duplicate responses and time to a trustworthy answer. Simulate interruption before delivery, after acceptance and after a reply. Include an account switch and a late answer.

The stretch goes further. Finish every recoverable exchange without retyping or manual reconciliation, including back-to-back outages.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/TaskDiscussion.swift, Kessik/Features/Assistant/TaskDiscussionView.swift, KessikTests/JobActivitySheetTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified before editing.** A task question lived only in the `TaskDiscussion` object of the open page. Opening another task closed that page, so a question that never reached the Mac was gone: the owner could not tell whether it arrived, had to pull to refresh, then retype it. An accepted question or a reply lost on the way back already recovered on reopen (the history read finds it).

**What changed.** `TaskDiscussion` keeps each unconfirmed question in memory, keyed by the whole account, job, repo and task. A page opened again for the same task takes the question back with its original request ID and reads history first. If the answer is there, the turn is marked "Answered while you were away". If it is not, the page shows "Sent before the connection dropped. Not confirmed yet." and Retry sends it once under the same request ID, so the mini answers it once. Another task or login never sees it. Nothing is saved to disk. Transport, receipts and the `task-ask` payload are unchanged. Advice still never reaches the worker (167) and the change note is untouched (162).

**Frozen workload** (`TaskOutageTests` in KessikTests/JobActivitySheetTests.swift): a simulated mini that keeps turns per login and task and answers a repeated request ID once; an owner model that can only open a task, ask, tap Retry, pull to refresh or retype. Six frozen scenarios (drop before delivery, after acceptance, after the reply, account switch mid-wait, late answer while another task is open, back-to-back outages) and three held-out ones (Chat opening question lost, accepted then a second outage, two logins on one task). Expected outcomes (0 lost, 0 duplicates, 0 leaks) are held apart from the code. The harness was identical before and after.

| Set | Lost | Duplicates | Leaks | Owner steps | Reconciles | Owner seconds |
|---|---|---|---|---|---|---|
| Frozen, baseline (main) | 2 | 0 | 0 | 12 | 2 | 58.5 |
| Frozen, result | 0 | 0 | 0 | 9 | 0 | 27.0 |
| Held out, baseline | 2 | 0 | 0 | 8 | 2 | 46.5 |
| Held out, result | 0 | 0 | 0 | 6 | 0 | 18.0 |

Scenario runs take 0.03 to 13 ms of wall clock each. Build and run times: baseline 178 s, candidate 1 37 s.

**Mutations** (each applied alone, then reverted): a ledger that ignores the task leaks in after-acceptance (2) and late-answer (4); a resume under a fresh request ID duplicates in after-acceptance, account-switch and accepted-then-second-outage; a ledger that ignores the account leaks in account-switch (3) and loses a question in two-logins-same-task. Each fails `testEveryOutageRecoversOnceWithoutLeaks`.

**Stretch (missed, owner call).** Counter 2 of 6. Candidate 2 sent the held question (same ID) on reopen without reading first: frozen steps 9 to 8, held out 6 to 4, all safety scores 0. Not shipped: it breaks the existing rule "a later appearance only reads", and it behaves differently when the activity sheet kept the object. Back-to-back stays at 3 steps: without a reconnect signal (outside this row's files), each dropped call after return needs one owner tap, so 1 open plus 2 Retries is the floor. That floor is unproven by independent review. Next test: whether the owner wants an automatic same-ID send on reopen.

**Owed.** A phone test across a real tunnel. The ledger is in memory only, so it does not survive the app being quit.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-172-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 492 tests, 1 skipped, 0 failures; Kessik build succeeded). TaskOutageTests: frozen lost questions 2 -> 0, owner steps 12 -> 9, owner time 58.5 -> 27.0 s; held-out lost 2 -> 0, steps 8 -> 6, time 46.5 -> 18.0 s; duplicates and leaks 0 before and after; three mutants each fail.
- Coordinator decision: reopening keeps "read first, then Retry", with no automatic resend, because the item says to preserve the current transport and receipt rules (reversal: candidate 2, resend under the same request ID on reopen).
- Open: stretch missed (back-to-back outages take 3 steps; the floor is unproven; needs a reconnect signal outside this row); the held question lives in memory only and is lost on quit; only the recovered question is marked as changed.
- Not verified: no real network or phone test; no independent review.
