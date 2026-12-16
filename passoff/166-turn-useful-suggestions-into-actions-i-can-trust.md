# 166. Turn useful suggestions into actions I can trust

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DA. Waits on 161.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

Chat recommends checking a task, reviewing a draft or opening a project. I should not have to copy a command into a different screen.

## What is fixed

For each supported recommendation with a verified destination, one deliberate tap takes me there with the correct context. Show the target before the tap. Unsupported advice stays honest. A suggestion cannot grant permission to act.

## Outcome and proof

Measure retyping and wrong destinations. Compare a valid suggestion with the same text in quoted material, a removed target, a pending review and a changed account. Include at least two destinations beyond boards.

The stretch goes further. Complete a mixed sequence of legitimate suggestions with no navigation detours, copied text or accidental actions.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AppCardView.swift, Kessik/Features/Assistant/ChatCardView.swift, KessikTests/ChatCardTests.swift, KessikTests/ChatTabTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified first.** At 1bcf783, Chat turned only two things into a tap: a structured place
card (`surface` proposal) and the board offer. A reply that said "Check task 42", "Review draft
#12" or "Open project site" in its own words drew plain text, so the owner had to retype or
navigate by hand. Baseline below.

**What changed.**
- `ChatCardView.swift`: pure `ChatSuggestion` (find, resolve, confirm), `ChatSuggestionDestination`
  (task, draft, drafts, project; every case only opens a page), `ChatSuggestionContext`,
  `ChatSuggestionOffer`, `ChatSuggestionState` and `ChatSuggestionButton` (title and target shown
  before the tap; accessibility ids `chat.suggestion.task.<n>`, `.draft.<n>`, `.drafts`,
  `.project.<name>` for row 184).
- Finding ignores quote lines, fenced code, quoted spans and backticks (a span stays only after
  "type", "send", "say", "enter", "run" or "tap", the old retype instruction), negated clauses, a
  user message, a reply with a card or proposal, and any reply whose topic read outside text
  (`tainted == true`).
- Resolving uses only the phone's reads under the account on screen: jobs (a missing, archived or
  proposed task gets an honest line and no button; a finished task opens with "Opening does not
  accept it"), the drafts read (a missing draft gets a line), and the project list of the same
  account (case is taken from the phone's list). No read yet means no button.
- `ChatView.swift`: the last reply is stamped with the account that read it; an account change
  clears the stamp. Buttons draw only for that stamp, with no reply, send or board answer pending.
  A tap reads jobs or drafts again, and `ChatSuggestion.confirm` must return the same target under
  the same account. Task opens the task page (`openThread`, which does not accept a result), drafts
  open the Drafts page, a project opens the Tasks tab grouped to it, as the drawer does. Otherwise a
  line says nothing was opened.

**Measured (frozen set of 30 replies, answers held outside the repo, scored by a script).**
22 cases C1 to C22 plus 8 cases U1 to U8 written before any code. Both sets were written by the
builder before coding, so U1 to U8 are unseen by the code but not by its author.

| | one-tap correct | retype or manual | wrong destination | exact cases | 100 passes |
|---|---|---|---|---|---|
| Baseline 1bcf783 | 1 (board) | 13 | 0 | 18/30 | 0.034 s |
| After | 14 | 0 | 0 | 30/30 | 0.185 s |

Quoted (C5, C6, C7, U4), removed (C8, C9, C10, C11), proposed (C13), account changed (C14, C21,
U6), unsupported (C15, U5), negated (C16, U7) and tainted (C17) all give no button. Pending review
(C12, finished task) opens the task page only. Stretch: every legitimate suggestion in the set,
including two in one reply (C19), reaches its target in one tap with no retyped text; 1 candidate,
target reached at the first attempt, tuning stopped. Not shown on a device or in a UI walk.

**Mutation checks** (applied together, then reverted): quoted text kept as own words, `confirm`
ignoring account and fresh read, and `outbox.submit` inside the tap. 17 assertions failed across
`testQuotedMaterialNeverBecomesASuggestion`, `testATapConfirmsTheSameTargetUnderTheSameAccount` and
`testASuggestionTapOnlyOpensAPageAfterAFreshConfirm`; the frozen score fell to 23/30 exact with 7
wrong destinations (C5, C6, C7, U4 quoted; C14, C21, U6 other account).

**Owed.** Drafts has no route to one draft, so a draft suggestion lands on the Drafts list with
the draft named on the button. Row 184 owns the independent interaction check. No phone test.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-166-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 514 tests, 1 skipped, 0 failures; Kessik build succeeded). Frozen 30 replies: one-tap correct 1 -> 14, retype 13 -> 0, wrong destinations 0 -> 0; three mutants together fail 17 assertions.
- Coordinator decisions: a draft suggestion opens the Drafts list with the draft named (a single-draft route needs DraftsView, another row; reversal: add that route); replies from an older mini that do not say whether outside text was read keep their buttons, as the board offer does (reversal: hide them).
- Not verified: no device, screen walk or VoiceOver; the ChatView tap flow is covered by a source-reading test only; the held-out replies were written by the builder; no independent review.
