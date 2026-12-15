# 162. Make the next decision obvious inside a task

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DB. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

I check an overnight task at 2 a.m. The worker has printed hundreds of lines since I last looked. I have ten seconds to decide whether to go back to sleep.

## What is fixed

Tell me what changed, whether anyone needs me and what remains unverified. Preserve access to the full evidence. A worker paused for input and a worker running checks must be distinguishable.

## Outcome and proof

Measure time and wrong decisions from opening the task to identifying the next responsible person. Compare a waiting question, stale progress, a failed check and a verified result with similar final lines.

The stretch goes further. Let me make the right call on the first screen even with the largest supported text and two workers on the same project.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/Features/Assistant/TaskThreadView.swift, Kessik/Features/Assistant/JobFollow.swift, KessikTests/JobActivitySheetTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap found before editing.** The task page (the embedded `JobActivitySheet`) started with "Ask about this task", then the worker's own reports, then the task, and only then the state word. A skim stopped at the first decisive word. In a report such as "40 of 41 tests passed; testSortOrder failed", that word was "passed". Old progress read "Working, 3 h ago" below "41 of 41 unit tests passed". With two workers in one project, the header named only the project. The task title appeared below the reports, or not at all for a verified task.

**What changed.**
- `TaskBrief` in `JobActivitySheet.swift` is a pure model, and the page now opens with it. It shows the task's own title first. A headline follows that names who acts next ("Needs you: ...", "Your turn: ...", "Working. Nothing needs you yet.", "Nothing needs you. Verified."). Then it shows what changed, quoted as "Worker: ...", and a line that says what is not verified. Each state has its own symbol and color.
- A worker that waits for input and a worker that runs checks never share a headline, symbol or tone.
- Only the phone's README check can say "Verified".
- A working job with no new event or output for 30 minutes says "Needs you: no progress for ...". The 30 minutes match the follow loop's quiet limit. Output is the printed `⏺`/`⎿` lines (`JobFollow.printed`), so a spinner that only counts seconds is not progress.
- A stopped or failing read says "Cannot confirm that the worker runs" with the age of the last check, and offers Check again.
- The full evidence stays below: worker updates, the full request when it is longer than the title, the activity view, the terminal and Reader links, and the reply path.
- `TaskThreadView.swift` needed no change.

**Measurement (frozen before edits).** The model is a scripted 2 a.m. skim, not a human trial. It reads top to bottom and decides at the first cue word. The cue words come from the app's own state words plus "passed"/"failed". It assumes 200 words a minute and 2 s a scroll. The iPhone 17 screen model is 40 characters by 35 rows at the default size and 13 by 11 at AX5. The baseline screen transcribes the c7dfb66 order. The expected answers live only in `KessikTests/JobActivitySheetTests.swift` (`TaskBriefDecisionTests`).

| Set and size | Wrong next person | First-screen right call naming the task | Estimated time to decide (sum) |
|---|---|---|---|
| Frozen 4 (waiting question, stale progress, failed check, verified), baseline, default and AX5 | 2/4 | 0/4 | 15.9 s |
| Frozen 4, after, default and AX5 | 0/4 | 4/4 | 16.5 s |
| Held-out 5, baseline | 5/5 | 0/5 | 21.0 s |
| Held-out 5, after | 0/5 | 5/5 | 14.4 s |
| Plausible failure: stale shown as live, AX5 | 1/4 | 3/4 | 15.9 s |
| Plausible failure: failed check summarized as a pass, AX5 | 1/4 | 3/4 | 12.9 s |

The time per case stays about 4 s, which is under the 10-second goal. The gain is correctness, not speed: a 10x time ratio is not meaningful here. The task title is read first, and that costs about 2 words a case.

**Tuning.** The stretch target, set after the baseline, was 0/4 wrong at both sizes, 4/4 first-screen at AX5 and 0/5 wrong held out. The counter used 2 of 6 candidates.
- Candidate 1 (brief, headline first; about 6.5 min): 0/4 wrong and 0/5 held out, but 0/4 first-screen naming the task.
- Candidate 2 (task title above the headline; 78 s): met the target.
- The full suite re-ran and repeated it.

**Answered.** The four frozen states and five held-out states now name the next person correctly in the model. A waiting worker and a working worker are distinct. AX5 with two workers in one project gets the right call on the first screen in the model.

**Still owed.**
- No human timing.
- No screenshot at AX5 on the simulator or device.
- The screen model's characters per row are an estimate.
- Failure wording relies on the worker's words. A report without failure words still says "Not verified", never a pass.
- The owner should open a Needs-input task and a Working task in the same project at the largest text size and confirm that the first screen shows the title and headline.

**Audit fixes, round 1 (found in audit).**
- B1: no test reached the waiting stage itself (status `waiting` with event `needs` or none). `testAWaitingWorkerNeverLooksLikeARunningOne` now covers both events, with and without a plain question. It asserts Needs you and the owner as next person, and a headline, symbol and tone that differ from a running job. Both of the auditor's mutants now fail it:
  - question headline set to "Working": 4 failures;
  - the whole waiting stage drawn as working: 20 failures.
- B2: a sheet opened from a chat card had no change time. It showed "Working. Nothing needs you yet." for about 35 minutes and never said "no progress". Now:
  - The sheet reads the jobs list once for the job's real `updatedAt`. This is the read-only `jobs` verb that the reply check already uses.
  - Until that time is known, the brief says "Last change unknown. Watching the worker", not Working.
  - Quiet is measured from the first read, and only across the time that was observed. A job that does not move for 30 minutes becomes "Needs you: no change seen for ...".
  - Stale progress now wins over a stopped read.
  - `testAChatCardJobWithNoChangeTimeIsNotDrawnAsLive` covers this path. A mutant that draws the unknown time as Working fails it with 3 failures.
- N3: `testStaleBoundaryAt29And30Minutes` checks the boundary: 29 minutes is Working and 30 is Needs you.
- N4: VoiceOver reads the brief as one label with the headline first. Check again stays a separate button.
- The frozen reader, cases and expected answers are unchanged. Rerun after the fixes: frozen 0/4 wrong and 4/4 first-screen at both sizes (baseline 2/4 and 0/4); held out 0/5 (baseline 5/5); the two plausible failures still score 1/4 wrong. Candidates used: 3 of 6.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, effort not set at launch (row-162-build). Auditors: Opus 5.5, effort not set (row-162-audit, blocking: waiting stage untested), Opus 5.5, medium (row-162-audit-2, clean). Relay passes: 0. Fix rounds: 1.
- Verdict: clean after fix round 1. Open (non-blocking): quiet time stops growing once reads stop, so a stopped read shows "Cannot confirm" rather than stale (deliberate, tested); the chat-card jobs-list read paths (read fails, job missing) are checked by reading the code only; a slow jobs reply delays the first card result once.
- Not verified: no human timing; no screenshot at the largest text size on a simulator or device.
