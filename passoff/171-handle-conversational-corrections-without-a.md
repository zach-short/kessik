# 171. Handle conversational corrections without a restart

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DA. Waits on 166.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I ask for the second item, then say I meant the other project. The list order has changed since the answer appeared.

## What is fixed

Let me correct the reference in ordinary language. An ordinal must refer to what I saw. Distinguish an unresolved choice from a valid one and respect topic changes. A correction cannot start work.

## Outcome and proof

Measure repeated facts and incorrect selections. Reverse two similarly named projects, retire the earlier item and insert an unrelated exchange. Include an explicit instruction that cancels the request.

The stretch goes further. Carry a chain of corrections across several recommendations with zero unintended changes or repeated project names.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/BoardAdvice.swift, Kessik/Features/Assistant/ProjectReadIntent.swift, KessikTests/ChatTabTests.swift, KessikTests/ProjectReadIntentTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap found before editing.** A board answer in Chat was already a frozen snapshot, so "the second one"
picked the row as shown. Everything else missed. "The second item" opened the project picker. "No, I
meant the third one", "I meant the other project", "I meant kessik-app", "never mind" and "cancel that"
all went to the home server as chat messages, which cleared the list. The owner had to type the
question and the project again.

**What changed.**
- `BoardAdvice.swift`: new `BoardTurn` and `BoardAdvice.turn(_:names:)`. They read a short reply against
  the list on screen. An ordinal (first to fifth, last, 1st, "the 3rd item") names the row as shown.
  "The other project" names the project asked about earlier in this board subject. Without one, it
  names the only similarly named project. A corrected project name ("I meant pine hills") reads that
  board with the original question. An unclear reference keeps the list and says why ("Which project:
  pine-grove or pine-hills?", "This list shows 3 rows"). A cancel drops the list. Anything else
  returns nil and goes on as before, so a topic change still clears the list. The advice now carries
  `said`, `earlier`, `picked` and `note`.
- `ChatView.swift`: the composer reads `turn` first, and only while a list is on screen.
  `followBoard` only opens a row page, reads a board, sets a note or drops the list. It never sends,
  prepares a row or starts work. A cancel shows "Cancelled. Nothing was started." Tapped rows record
  `picked`. No modifier was added to the long chain.
- `ProjectReadIntent.swift`: `project(_:names:)` is now internal so a correction uses the same
  matching as a board read.

**Measurement.** `BoardCorrectionWorkloadTests` in `KessikTests/ChatTabTests.swift`. It holds 8 frozen
conversations (36 turns), and their expected references are kept separately. They cover a reorder
before the ordinal, two similar names in reverse order, a retired first item, an unrelated exchange,
an explicit cancel, a chain of five corrections across three recommendations, unresolved choices and
a correction worded as "start". A separate set of 4 conversations (15 turns) uses phrasings that
were written at the same time but never tuned against. The harness plays each turn the way
ChatView does and counts four things. Wrong is a page or list the owner did not mean. Repeated is
the facts the owner must type again. Sent is a correction or cancel that went to the server. Missed
cancels is the fourth.

| Router | Frozen (wrong / repeated / sent / missed cancels) | Held-out | Score time |
|---|---|---|---|
| Baseline, before edits | 2 / 14 / 13 / 2 | 0 / 12 / 8 / 2 | 12 ms |
| After (candidate 1 of 6) | 0 / 0 / 0 / 0 | 0 / 0 / 0 / 0 | 6 ms |
| Mutation: ordinal ranked now | wrong 3, repeated 6 | | |
| Mutation: correction sends | repeated 36, sent 22 | | |
| Mutation: cancel not understood | sent 2, missed 2 | | |
| Mutation: cancel keeps the list | wrong 2, missed 2 | | |

I also applied three mutations to the real code at the same time and reran the tests. Board order
in place of the shown order made the frozen set score wrong 2 and repeated 4. `send(` in place of the
board read for a correction failed the source guard. A cancel that kept the list failed the source
guard. All were reverted. Stretch: the chain types each project name once (asserted) and changes
nothing it should not. Tuning stopped at the first verified target.

**Left owed.** Not tried on a phone: the note lines and the reread for a corrected project. "The other
project" prefers the earlier project in the subject over a similar name; the owner may want the
reverse. After the correction, the owner sees the other project's list and picks again. The earlier
ordinal is not carried to a list the owner has not seen.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-171-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 530 tests, 1 skipped, 0 failures; Kessik build succeeded). BoardCorrectionWorkloadTests: frozen 8 conversations wrong 2 -> 0, repeated facts 14 -> 0, corrections sent 13 -> 0, missed cancels 2 -> 0; held-out 4 conversations repeated 12 -> 0, sent 8 -> 0, missed cancels 2 -> 0. Three mutants applied to the real code each fail their test.
- Coordinator decisions: "the other project" prefers the project asked about earlier (reversal: prefer the similarly named one); an ordinal is not carried to a list the owner has not seen (reversal: carry it).
- Not verified: no phone test or screen walk; the held-out phrasings were written by the builder; no independent review.
