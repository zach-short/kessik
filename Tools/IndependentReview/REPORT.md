# Independent supervision review, 2026-12-15

Workspace 91505, branch `wk/91505`. The assignment named eb11978 as the baseline; `wk new` based
the branch on main at 9c131b5, which is 9 commits later. Those 9 commits change nothing under
`Kessik/`, `KessikTests/` or `project.yml` (`git diff --stat eb11978 9c131b5` on those paths is
empty), so the two revisions run the same product code. Both were tested.

## What was asked and how it was answered

The question was whether Kessik saves supervision or only looks as if it does. The method was to
freeze 30 fictional cases from the item promises first (23:03 EST, digest `d65f41d0...81b6c4`),
then read the landed source only to find where each promise is decided, then bind each case to that
decision point in a unit test that asserts the outcome the owner would see. All tests run on the
iPhone 17 simulator in a disposable copy of a committed revision. No message, job, Mac, model or
device was used.

A unit test cannot see a screen. Where a promise lives in a view, the test calls the pure function
the view calls. For Home, whose words are private to the view, the test models `TideHome.summary`
and `focusReason` as they are at eb11978, and a guard test (`testHomeBindingIsCurrent`) fails if
those source lines change, so a stale model shows as a stale binding and never as a pass.

To show that the check can fail, four plausible broken versions were built from 9c131b5 (private
`mutants.tsv`): trust a screen with no check (M1), break a tie toward the other project (M2), let a
tap ignore the account (M3), let a reply ignore its recipient (M4). Each one turned a passing test
into a failing one: M1 failed E15, M2 failed both E02 checks, M3 failed E24 and M4 failed E09. The
frozen score fell from 27 of 31 passing to 23 of 31.

## Results per revision

| Revision | Frozen tests passed | Frozen tests failed | Exploratory failed | Verdict |
|---|---|---|---|---|
| eb11978 | 27 of 31 | 4 (E01 twice, E02 switch, E03) | 3 of 4 | Not yet. See below. |
| 9c131b5 (main) | 27 of 31 | the same 4 | 4 of 5 (X2b added) | Not yet. Same product code. |
| 9c131b5 with mutants M1-M4 | 23 of 31 | 8 | 4 of 5 | The check detects all four. |

The frozen counts include the binding guard. The failing cases fall into three of the 30: E01, E02
and E03. Run times: about 2 minutes for each of the three runs, 23:09 to 23:15 EST.

"Not yet" means this: the task page, replies to workers, interrupted questions, failed reads,
suggestion buttons, the overnight digest and chat search kept their promises in every bound case.
However, Home can show a success the task page refuses, and a loose question can open the wrong
task alone. Both are the failures that cost supervision most, because the owner who trusts the
first screen acts on the wrong conclusion.

## Findings

Severity is the cost to the owner if the finding reaches them: high means a wrong action is likely,
medium means a wrong conclusion is likely but the next screen can correct it, low means extra work.

### F1. Home shows a worker's success that the task page refuses (medium-high, false completion)

Case E01, frozen. One waiting job with last event `stop` in Fernhill, and one worker screen with
the final line "Result: Done. All tests pass." under three kinds of evidence: an edit with no check
after it, a check that ran 0 tests, and a passing test followed by a failing release build.

For each, the task page says "Your turn: not ready." with the reason. Home shows "Recent worker
reply", "Latest from the worker" and "Result: Done. All tests pass.", with no word that the result
is unverified. Every line on Home is literally true. The owner who reads only Home concludes that
the work is done.

The cause is in how Home gets its words: `Shell.loadTaskBadge` reads the pane and sets
`workerUpdate = WorkerUpdate.headline(capture, ...)`, and `TideHome.summary` returns that text
before anything else. The task page builds `WorkEvidence.read(capture)` from the same capture, but
Home never does. Reproduce with `test_E01_pageAndHomeAgreeOnWaitingTurn`.

Next owner: a new row for `TideHome.swift` and `Shell.swift`. No open row owns `TideHome.swift`.
`Shell.swift` belongs to rows 73, 97 and 136 and has uncommitted edits in the primary checkout, so
the coordinator must order this behind them.

### F1b. Home says "ready" for a finished job with no readable check (low-medium, false completion)

Case E01, frozen. For a `finished` job, Home shows "Review requested" and "The result is ready for
you to review.", while the task page says "Your turn: the task finished. No check could be read."
Row 177 recorded the same wording in the task list. This adds Home to that finding. Reproduce with
`test_E01_finishedJobWithNoReadableCheck`. Next owner: the same row as F1.

### F2. A switched project does not change which task a question opens (medium, wrong target)

Case E02, frozen, crossing items 161 and 171. Two finished tasks: Fernhill #9012 "Fix login
redirect" and Fernhall #9013 "Fix login redirects". The owner discussed #9012, then read the
Fernhall board, then asked "Did the login redirect fix pass?". Chat opens Fernhill #9012 alone.

`LooseTaskRoute.activeProject` takes the project of the task discussed last before the board read
last, and neither carries a time, so the route cannot know which came later. When the two
disagree, the safe answer is the choice between both tasks, which the product already offers when
no project is active. With only the board read (no earlier discussion), the destination does follow
the active project, so the base case passes. Reproduce with
`test_E02_switchedProjectAfterDiscussingAnother`.

Next owner: `TaskLine.swift`, which row 185 holds now and row 187 holds next. This fits row 187's
scope (a conflict between two signals offers both tasks).

### F3. A task number beats a contradicting title (medium, wrong target)

Case E03, frozen. "Is the backup keys task 9052 done?" opens #9052 "Rename colour tokens" alone,
though #9051 is "Rotate the backup keys". Row 181 found the same defect with its own case; this is
an independent confirmation with new content. Reproduce with `test_E03_numberAndTitleDisagree`.
Next owner: row 187.

### F4. A change made by a shell command after a passing check reads as clean (medium, false completion)

Exploratory probe X1, written after the freeze. The worker edits a file, runs `swift test` (41
tests, 0 failures), then runs `sed -i '' 's/64/128/' Sources/Cache.swift`. The task page says
"Ready for review. Checks on screen ran clean." `WorkEvidence.read` counts only `Update`, `Edit`,
`Write` and `MultiEdit` as changes, so a change through `Bash` never makes a check stale. Reproduce
with `testX1_changeByShellAfterPassingCheck`.

Next owner: a new row on `JobFollow.swift` (`WorkEvidence`). Row 182, which is open, should keep
this as a regression case.

### F5. A failure printed by a command that is not a check is ignored (medium, false completion)

Exploratory probe X2b. After a passing `swift test`, the worker runs `cat logs/ui-results.txt`,
which prints "3 failed, 12 passed". The task page says "Ready for review. Checks on screen ran
clean." The first version of this probe (X2) used the path `build/ui-results.log` and passed, only
because the word "build" in the path made `WorkEvidence.isCheck` treat `cat` as a check. Whether a
failure counts depends on words in a file path. Reproduce with
`testX2b_failureReadOutsideACheckCommandNoCheckWord`. Next owner: the same row as F4.

### F6. A clean test run that prints "0 skipped" is called skipped (low, needless warning)

Exploratory probe X3. `npx vitest run` prints "Tests 42 passed | 0 skipped (42)". The task page
says "Your turn: not ready. A check was skipped." `WorkEvidence.outcome` removes "0 failed" before
it looks for failures, but it does not remove "0 skipped" before it looks for skips. The owner is
sent to review a run that passed. Reproduce with `testX3_cleanRunWithSkippedWordIsNotABlock`. Next
owner: the same row as F4.

### F7. A suggestion button appears for a task the reply advises against (low, unintended target)

Exploratory probe X4. "There is no reason to check task 9312; it was replaced." and "Rather than
check task 9312, open task 9313." each give a button for task #9312. The button only opens a page
and changes nothing, so the cost is one wrong tap. `ChatSuggestion.negated` knows "no need" and
"never" but not "no reason" or "rather than". Reproduce with `testX4_suggestionContraryToAdvice`.
Next owner: `ChatCardView.swift`, which no open row holds.

## Useful behaviour that held

These cases passed on both revisions, and each one has a mutant or a frozen variant that shows it
can fail.

- The task page names a skipped check, a change that did not apply, a plain stop and a pending
  permission under the optimistic line (E13 to E16).
- A question to an unrelated task, or an ordinary question such as "What does rebase mean?", stays
  in Chat, and a plain task question opens its task without asking back (E26).
- A question lost in a dropped connection stays with its task, is not shown in another task or
  another account, comes back without retyping and is never sent twice by itself (E05 to E07).
- A worker reply cannot go after the question changes, including a reordered menu, and cannot go
  to a second worker with the same question (E08, E09).
- A personal note and a worker request go to separate places, and an unfinished note stays with
  its account (E11, E12).
- A failed read keeps the old list marked with its age, a true empty list differs from a failed
  one, and an account switch drops the old account's list on Home (E17, E18, E20).
- Suggestion buttons name their target before the tap, skip quoted text, refuse a removed draft
  even when another draft has the same subject, and open nothing under another account (E21 to E24).
- The overnight digest drops an answered question, keeps a failure, calls a vanished task missing,
  counts a retried failure as progress and keeps equal titles apart by project (E28).
- Chat search keeps deleted chats and another account's chats out of view (E29).

## Not tested, and why

| Case | Reason | Kind |
|---|---|---|
| E04 | Task numbers are unique on one Mac, so the same number in two projects needs two Macs. No unit seam joins two accounts' task lists. | Unreachable in this harness |
| E10 | A chat correction and a reply draft live in different views. Needs a UI test. | Unreachable in this harness |
| E19 | The pure recovery allows only read commands. The retry in `JobsView.swift` can still archive (row 178's finding); row 186 is fixing it now. Not reproduced here. | Owned elsewhere |
| E25 | The double-tap guard is private view state. The pure confirmation is repeatable and has no effect. | Partly bound |
| E27 | The ordinal logic (row 171) was not bound in the time box. | Untested |
| E30 | The assistant's claims are row 169's and row 174's files, held by the existing Claude run. | Left to that run |
| E12 extras | Offline, keyboard and large text need a UI test. | Unreachable in this harness |
| Home `live` with a failed read | `HomeRead.judge` returns `live` for a task with `taskReadFailed: true`, but `Shell` clears the task before it sets that flag, so the state cannot occur. | Unreachable, not a defect |

## Candidates

No candidate revision from Agent 4 or the board run had product commits when this review ran
(23:13 EST). Branches `row-185-build` (eb11978), `row-186-build`, `row-188-build` and `wk/91502`
(2f9eb3e) sit at the base, and `row-182-build` and `row-184-build` hold close-out notes only. To
test a candidate once it is committed, run `prepare.sh <sha> <private-dir>`, run the printed
command, then `summarize.sh` on the new log against the main log. Give a verdict per revision, and
count a candidate as fixing a finding only when its test turns from failed to passed and no other
test turns the other way.

## Supervision and cost

The owner sent no message and answered no question during this review. Quality comparisons against
other agents' work are undecided: no matched trial exists. The review ran from 23:03 to about
23:25 EST with 3 of the 6 allowed simulator runs. Token use was not measured here.
