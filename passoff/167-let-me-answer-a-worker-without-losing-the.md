# 167. Let me answer a worker without losing the question

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DB. Waits on 162.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A worker asks me to choose among several similar options. I want advice first. By the time I return, the worker may be asking something else.

## What is fixed

Keep advice separate from the actual worker response. I can understand each option, see the recipient and reach the existing reply control without opening Terminal. A changed question makes the earlier choice unusable.

## Outcome and proof

Measure lost context, wrong recipients and actions to reach a valid reply. Try long choices, an unsupported prompt and two workers with identical questions. Simulate all replies.

The stretch goes further. Move from a long technical question to a confident choice in one visit, even with interruptions and large text.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/TaskDiscussionView.swift, Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/Features/Assistant/TaskThreadView.swift, KessikTests/JobActivitySheetTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified before editing (code reading at fe6aabf).** Advice already stayed apart: Ask about this
task sends only the read-only `task-ask` payload, and its composer is not the reply field. Three real gaps:

1. A tapped option filled a bare digit ("2"). `JobReply.check` refuses a leading digit, so the choice
   control could never send. The owner had to clear the field and type a word.
2. The reply draft outlived the question. If the worker asked something else while the owner read advice,
   the old choice stayed in the field and could be sent against the new question. `send()` only compared
   the question at the start and end of the send itself.
3. The reply control never named its task: "Reply to the worker" and "Send the reply to the task". With two
   workers asking the same question, only the brief at the top told them apart. The advice page labeled a
   live, changing question "when opened" and never said it had changed.

**What changed.**
- `ReplyDraft` (JobActivitySheet.swift) holds the reply text, the task it goes to and the question that was
  on screen when the owner started it. It can be sent only to that task while that question still shows.
  A changed or vanished question drops the choice and keeps it readable in a notice ("Not sent: ... Choose
  again", with the earlier question). Free text written while no question showed attaches to the question
  that then appears. Permission and setup prompts take no choice.
- A tap fills "Option N", which the reply check accepts. A tap on another option replaces it. The picked row
  is outlined and marked selected for VoiceOver. A line under the field says what the option means (three
  lines at most; the full text stays in the list above).
- A recipient line sits above the field ("To task 52: Update the Mac release notes · demo-app"). The field
  placeholder and the send label name the task number. A change of target clears the draft.
- Advice page (TaskDiscussionView.swift): it now says that answers are advice, never reach the worker, and
  that the reply goes from the task page to task N. If the worker's question changes while the page is open,
  it says so and quotes the earlier question.
- Row 162's brief is untouched. TaskThreadView.swift and TaskDiscussion.swift were not edited.

**Measurement.** It uses a frozen set of simulated visits (KessikTests/JobActivitySheetTests.swift,
`ReplyChoiceVisitTests`): A long choices, B unsupported permission prompt, C two workers with an identical
question, D question changes after advice. The unseen set, written with it and not used while building, has
E twins plus a reworded question, F options swapped under the same title and G nine long options. The
owner's intended picks sit in a separate table that the code under test never reads. Each visit: a first
pick, then Ask (open, type, send), then Back, then maybe a new question, then sends until one is valid. A
recorder stands in for the sender, so no worker is contacted.

| Set | Policy | wrong recipient | stale sent | advice sent | wrong choice | lost context | actions |
| --- | --- | --- | --- | --- | --- | --- | --- |
| frozen | baseline | 0 | 1 | 0 | 1 | 7 | 24 |
| frozen | change | 0 | 0 | 0 | 0 | 0 | 19 |
| unseen | baseline | 0 | 2 | 0 | 2 | 8 | 24 |
| unseen | change | 0 | 0 | 0 | 0 | 0 | 20 |

Per visit, actions to a valid reply went from 8 to 6, or to 7 with an interruption. In the baseline, 2 of
those 8 actions went to rewriting the refused digit. B sends nothing in both versions: the brief says the
worker asks permission and the terminal link stays the way to answer. Each scored visit runs in under 0.05
ms. The full suite ran in 46 s (19:07:12 to 19:07:58). Wall clock from the first edit to the first green run
was 18:58 to 19:04.

**Plausible failures score worse.** Policy mutants: advice-as-reply sends advice 3 times (real code: 0),
stale-send sends 3 stale replies (0), other-worker gives 2 wrong recipients (0). A source mutation run
removed the question and recipient checks from `sendable` and the drop in `questionChanged`. With it, 6
of 11 item 167 tests failed (14 assertions), including `testAStaleChoiceCannotBeSent` and
`testAReplyNeverGoesToTheOtherIdenticalWorker`. The source was then restored and the suite re-run green.

**Stretch (separate from acceptance).** The target, set after the baseline: one visit to a valid, correctly
addressed choice in at most 7 actions with an interruption. At AX5 the recipient line, the meaning and the
field must fit one screen (11 rows of about 13 characters). The first candidate met it in the model: all 6
answerable visits reached it, using 7 to 8 rows. Counter: 1 of 6 candidates, stopped at the first verified
target. The AX5 figure is a character-count model, not a rendered screen.

**Still owed and not verified.** No simulator walkthrough at the largest text size or with VoiceOver.
Nobody has checked on a real pane that a worker reads "Option 2" as the intended pick. A failed pane
read also sets the question to nil, which drops a choice; the owner then taps it again (one action). This
is intentional and errs toward not sending.

**Coordinator decision, 2026-12-15 (reversal: return to the bare "Option N").** The reply sent to the worker
is now "Option N: <option text>", so the worker can check the pick against its own list. It still starts
with a word, so the leadingDigit rule holds. If the option text would fail the reply check (an @, a line
break, over 500 characters), the reply falls back to the bare "Option N". Tests that compare the reply text
were updated, and a fallback case was added. The frozen-visit scoring now reads the option number from
either form. The outcome table above is unchanged: the full suite reran with 484 tests, 1 skipped, 0
failures, and every ITEM167 total matched the earlier run.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-167-build). Auditor: Opus 5.5, medium (row-167-audit, non-blocking). Relay passes: 0. Fix rounds: 0. Coordinator decision: the reply is "Option N: <option text>", bare "Option N" when the text fails the reply check; reversal: bare "Option N".
- Verdict: non-blocking. Supported by the code: an option tap now makes a sendable reply (8 to 6 actions per visit), and a stale choice cannot be sent (all three send paths check ReplyDraft.sendable twice). Unproven: "lost context 7 to 0 and 8 to 0" is true by construction (the before model adds lost context by rule, and the after score checks that the new elements exist); the before model assumes the owner never notices the new question, which fe6aabf already showed.
- Open (non-blocking): testAdviceNeverReachesTheReply is close to a tautology (separation holds by structure); Recipient omits Mac and account (send() checks the account and a recipient change resets the draft); a failed or slightly different pane re-read drops a valid choice (errs toward not sending).
- Not verified: no simulator walkthrough at the largest text size or with VoiceOver; no real worker pane read "Option N: text".
