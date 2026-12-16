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

## Close-out, 2026-12-15 (fix round 1)

Continued on `row-161-build-pass2` (row-161-build plus main; main had only non-Swift commits).

**B1, fixed.** The typo-tolerant progress check removed any 5+ letter word one letter away from a
progress word, and a question with no words left fell back to the task discussed last. "Did the
stack fix land?", "did the parsing fix pass?" and "did the broker fix work?" each opened #41. Now
(TaskLine.swift, `LooseTaskQuestion`):
- A word one letter away from a progress word ("stack", "parsing", "broker", "finsh") is never
  dropped while reading the text. It counts as a word that names work when a plain progress word
  stands beside it or when a current task uses it. Only otherwise is it read as a mistyped
  progress word.
- The task discussed last is used only when the question points back ("it", "its", "this",
  "that") and no word was left unexplained. "Did the stack fix land?" never means #41.
- A plain progress word that is also in a task's name ("the stuck fix", a job "Fix stuck uploads")
  names that task when another progress word remains. When the question points back and such a
  word names another task, the question stays in Chat.
- A word as written beats a word one letter away when two tasks fit ("stack" is #90's word, not
  #91's "stuck").
The three questions are tests (#90 "Add stack trace to crash reports" present in the first, and
also absent, where the question stays in Chat). On 4bde667 they fail: each returns #41
(commit 41d5a55 holds the tests alone; run log shows 4 assertion failures).

**N1, made real.** `sendPending` now keeps the board read last (`let boardRead = boardProject`)
before it clears the board state, and the loose route uses it. The project of the task discussed
last still comes first. Test: with no task discussed, a home-server board read opens #57, a
kessik read opens #41, a site read offers both; with #63 discussed, kessik wins over a home-server
read.

**N2, made testable.** `LooseTaskRoute.of(...)` (TaskLine.swift) is a pure function that returns
the destination: `.taskAsk(job)`, `.choose(jobs)` or `.chat`. It has no worker case. ChatView
calls it before and after the fresh read and performs the result. Tests: a resolved question
returns `.taskAsk`; the frozen evening and the probes score the same through this route as
through the frozen router; a source check fails if `askLoose` or `chooseLoose` names
`openThread`, `TaskThreadTarget`, `send(`, `openActivity` or `approve(`, or if the `.taskAsk` case
does not call `openDiscussion`. The auditor's mutation (`.taskAsk` to `openThread(item)`) was
applied and run: 3 assertions in `testChatOpensOnlyTheReadOnlyDiscussionForALooseQuestion` failed, then the file was restored.

**N3, fixed.** A tapped choice now reads the jobs again (`freshJobs`) and opens only if
`LooseTaskRoute.confirm` finds the same job as offered: same number, project, path, task and
session, current and unarchived. Tested for a match, a task not offered, an archived task, a
changed task and a missing task.

**N4, disclosed.** The held-out evening arrived in 4bde667 together with the resolver. Git cannot
show that it was written before the resolver; that claim in the first close-out is unproven.
The round 1 probes below were committed alone in 41d5a55, before the fix commit.

**N5, open.** The refusal list is fixed words. "Did the auth fix pass, kick it off again" is
accepted as a question. It can reach only the read-only task-ask, never the worker.

**Measured.** The frozen evening, its expected answers and the scorer are byte-identical to 3e93311
and 4bde667. Unseen typo probes (18, written before this fix, in `LooseTaskWordTests.probes`, run
with #41 discussed last and kessik active, jobs #90 and #91 added):

| Set | Before (4bde667) | After |
|---|---|---|
| Frozen evening (16) | 0 wrong, 0 avoidable, 0 numbers | 0 wrong, 0 avoidable, 0 numbers |
| Held-out evening (12) | 0 wrong, 1 avoidable | 0 wrong, 1 avoidable |
| Baseline / naive on frozen | 0/12/12, 1/7/6 | 0/12/12, 1/7/6 (unchanged) |
| Round 1 probes (18) | 8 silent wrong opens (all #41), 1 avoidable | 0 wrong, 2 avoidable |

The two avoidable probes stay safe: "is the backup log thing runing?" stays in Chat, and "is that
stuck fix done?" stays in Chat because it points back while "stuck" names #91. Timings: loose-test
run before the fix 242 s (with build); candidate 3 (this fix) 108 s; full suite 140 s (478 tests, 1 skipped, 0 failures; 471 before plus 7 new).
Tuning counter: 3 of 6 candidates used (1 this round), stopped at the first verified target.

**Left owed.** The phone test with the live mini. Word forms beyond simple stems. The synonym
list is fixed. N5 above. The routing seam between `LooseTaskRoute` and the view is checked by
reading the source, not by driving the view.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builders: Opus 5.5, effort not set at launch (row-161-build, worktree lost before fix round, branch kept at 4bde667); Opus 5.5, medium (row-161-build-pass2, fix round 1). Auditors: Opus 5.5, effort not set (row-161-audit, blocking: typo cue consumed content words), Opus 5.5, medium (row-161-audit-2, non-blocking). Relay passes: 1. Fix rounds: 1.
- Verdict: non-blocking after fix round 1. Auditor's 22 routes: 6 silent wrong opens on 4bde667, 0 now. Open (non-blocking): "is it blokced?" with a task discussed now stays in Chat (one avoidable turn, never a wrong open); the source-reading routing test would miss a renamed or wrapped call; askLoose shows no notice on some failed fresh reads (same as prepareTasks); duplicate words in the `stop` set; looseJobs not cleared after a failed choice.
- Not verified: the SwiftUI dispatch by driving the view; a phone test with the live mini.
