# 161. Understand which task I mean in ordinary chat

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DA. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I ask whether the auth fix passed. Yesterday I called it the login change. Another project has a similar task.

## What is fixed

Open the right discussion when current evidence identifies one task. If two fit, let me choose between those two with their projects visible. An unrelated question stays in Chat. A lookup cannot send instructions.

## Outcome and proof

Measure avoidable follow-up turns to reach the right task. Change only the active project, archive status or worker number and verify that the destination changes or becomes uncertain.

The stretch goes further. Resolve a whole evening of follow-ups without making me find a task number or opening a wrong task.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/TaskLine.swift, KessikTests/ChatTabTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified first.** Before this change, Chat opened a task discussion only for a numbered
question from a fixed list (`NamedWorkerRequest`) or a pronoun lookup that read the cards of the
last turn (`ChatTaskLookup`). The board fixes (344ac17, 1503e22, 0ab6e09, 68abb41) resolve project
names for board reads only. "Did the auth fix pass?" went to the model, which cannot open a task.

**What changed.** `LooseTaskQuestion` (TaskLine.swift) reads one question in loose words. It
requires a question and a progress word ("pass", "done", "going", "need"), and it rejects any text
that has an action, a condition or a second sentence. It matches the remaining words against each
current, unarchived job: the task text, the project name and the owner's own request that produced
a card for exactly that job (same number, project, path and task). Matching accepts stems,
synonyms (auth and login), clear abbreviations and one-letter typing errors. Ties go to generic
words the owner used before ("the login change"), then to the active project (the project of the
task this chat discussed last, else the board read last). Two or three remaining fits show a
choice with the project and worker number on each line. No fit sends the text to Chat. "Did it
pass?" names only the task this chat discussed last, and an unrelated Chat turn clears that.
ChatView reads the jobs again before it opens anything and opens the read-only task discussion
(`task-ask`). Nothing reaches the worker. The numbered-question path now uses the same helpers.

**Measured (frozen 16-question evening, KessikTests/ChatTabTests.swift, expected answers held
only by the scorer, workload committed in 3e93311 before the resolver).**

| Router | Wrong destinations | Avoidable follow-up turns | Task numbers needed |
|---|---|---|---|
| Before (baseline) | 0 | 12 | 12 |
| Naive shortcut (first shared word) | 1 | 7 | 6 |
| After | 0 | 0 | 0 |

The held-out evening (12 questions, written before the resolver, run once, not tuned) gave
0 wrong, 1 avoidable turn ("any news on the backup rotation?": "rotation" does not match
"rotate", so the question stayed in Chat) against a baseline of 9. Mutation tests: changing only
the active project moves "did the auth fix pass?" between #41, #57 and a choice of both;
archiving #41, then #57, changes the destination to #57, then Chat; renumbering #41 to #44 makes
"did it pass?" uncertain and turns "the login change" into a choice. Instruction texts and
unrelated questions stay in Chat. Timings: baseline workload run 49 s; candidate 1 failed to
compile (a modifier chain too long); candidate 2 met the stretch in 28 s; full suite 56 s.
Tuning counter: 2 of 6 candidates, stopped at the first verified target.

**Left owed.** A phone test with the live mini: ask a loose question, check that the discussion
opens on the right task and that the worker receives nothing. Word forms beyond simple stems
(rotation and rotate) are not matched. The synonym list is small and fixed.
