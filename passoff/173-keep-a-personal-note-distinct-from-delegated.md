# 173. Keep a personal note distinct from delegated work

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DC. Waits on 168.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I am adding a private reminder while an agent task is waiting. The two actions must never be easy to confuse.

## What is fixed

Let me predict where my words go before committing them and recognize the result immediately. Preserve the current distinction between a personal note and a worker request, including failure and cancellation.

## Outcome and proof

Measure errors choosing the intended destination and time to recover an unfinished note. Use the same words for each intent, with the keyboard present, offline and at large text sizes.

The stretch goes further. A first-time user can record a reminder, find it again and return to the waiting worker without any doubt about what was sent.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/TasksView.swift, KessikTests/TaskUITests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**What changed and why.** The Tasks page already kept the two intents apart: Ask agent opens
Chat with no words, and the note editor sends only `task-add`. The measured gaps were losing an
unfinished note and one cut word at the largest text size. `TasksView.swift` now keeps the
note draft and every unsent note in `NoteEntry`, stored per account in `NoteDrafts` (memory
only, never on disk, never shown under another account). Cancel and a swipe down keep the draft.
The button then reads "Finish note", and its accessibility label stays "New note" with the
value "Draft kept". The editor says "Cancel keeps this draft on this phone. It is not sent." and
has Discard. A note on its way is the first row under the buttons, labelled "Personal note ·
Saving to your Mac". A failed or offline note says "Not saved yet · Personal note, kept on this
phone. No worker gets it." and offers Try again and Edit. Select tasks and Archived tasks rebuild
the page, and the note now survives that. At accessibility sizes the two buttons stack, so
"agent" is no longer cut. In Personal notes, a row "All tasks · N waiting for you" returns to the
full list in one tap.

**Method.** First, a refactor that kept behaviour the same moved the page's note logic into
`NoteEntry`, which the view calls. Then a frozen harness (`NoteDestinationTests`, sha 262e50f
of the class text) ran 48 attempts: 4 sets of words, each meant as a note and as a worker request,
under plain, keyboard up, offline, cancel mid-way, send failure and largest text. The intent
stays in the fixture. The simulated owner reads only the button title words that fit at real
layout values: 402 pt width, Theme insets, the system subheadline font at the category, and the
measured SF Symbol width. It also reads the editor title and line. One harness fix came before
any behaviour edit: the policy now ignores cue words in a sentence that says "not".

**Baseline then result** (same harness, `-only-testing` runs of 55 to 124 s each, harness itself
under 0.02 s):

| Measure | Baseline | Result |
|---|---|---|
| Wrong destination (of 48) | 0 | 0 |
| Guessed buttons | 0 | 0 |
| Characters typed again | 183 | 0 |
| Recovery steps (taps plus keystrokes) | 199 | 12 |
| Recovery time, modelled (1 s a tap, 0.4 s a character) | 89.2 s | 12.0 s |
| Title words cut at the largest size | 1 ("agent") | 0 |

12 steps is the floor: 12 interrupted note attempts each need one tap (Finish note or Try again).
Held-out words (36 attempts, including a two-line note) give 0 wrong, 0 retyped and 9 steps.

**Mutations, each a real source edit, restored after:** New note routed to Chat gives 24 wrong.
Ask agent opening the note editor gives 24 undelivered. With neutral editor copy as well, it gives
48 wrong. Cancel clearing the draft gives 61 retyped. A failed send dropping the note gives 244
retyped. Each one fails `testFrozenEntryAttempts`.

**Questions answered.** Is the distinction already safe? Yes: the baseline makes 0 wrong
destinations, and that holds. Is an unfinished note lost? It was, on Cancel and when offline with
a page rebuild. It no longer is.

**Owed.** Nothing here ran the UI tests or `UITests/walk.sh`, so the labels keep their names but
there is no screenshot at the largest size. The keyboard-up case is modelled: the title alone
counts while the keyboard is up. Drafts do not survive quitting the app, by design (memory only).
The stretch has no first-time-user check yet. The way back to the waiting worker is counted from
the code: 2 taps in a menu before, 1 labelled tap now.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-173-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 519 tests, 1 skipped, 0 failures; Kessik build succeeded). Frozen 48 attempts: wrong destination 0 -> 0 (already separate), retyped characters 183 -> 0, recovery steps 199 -> 12 (one tap per interrupted attempt), modelled recovery time 89.2 -> 12.0 s, cut title words at the largest text size 1 -> 0; 36 unseen attempts 0 wrong, 0 retyped. Five mutants each fail.
- Coordinator decisions: drafts stay in memory only (reversal: persist on the phone, the owner's privacy call); "Finish note" kept (reversal: other wording).
- Not verified: UI tests and walk.sh not run; no screenshot at the largest size; keyboard-up modelled; drafts lost on quit; no first-time-user check; no independent review.
