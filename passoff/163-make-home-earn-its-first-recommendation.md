# 163. Make Home earn its first recommendation

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DC. Waits on nothing.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

Three projects compete for attention. A recent success looks exciting, an older issue blocks work and the most recent conversation is archived.

## What is fixed

Give the most useful current action a defensible reason and a matching destination. Respect existing pin and privacy choices. If the available data cannot support a recommendation, say what is missing.

## Outcome and proof

Measure irrelevant first choices and taps to the right destination. Vary urgency, stale reads, closed items, due dates and pins while keeping titles alike. Check the case with no work.

The stretch goes further. With a long mixed project history, let me resume the most consequential work without checking a second project for something more urgent.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/TideHome.swift, Kessik/Features/Assistant/ProjectInspection.swift, KessikTests/AssistantTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap found before editing.** Home's first choice was the live task whenever one existed, because
`TideFocus.pick` reads jobs only and the note list sat under "Other projects". That broke the settled
order (HANDOFF 2026-12-15: a waiting question, a due note, work in progress, a recent failure, an open
item): a fresh success or a running job led while an older overdue note waited below, and an overdue
note in the live task's own project was dropped by `excluding`. A waiting question already led at any
age, archived jobs and done notes were already ignored, so those parts were kept.

**What changed** (`Kessik/Features/Assistant/TideHome.swift`):
- `HomeLead.choose` decides the first choice across both lists. A note due today or overdue leads
  unless the live task is a waiting question. A pin still only breaks ties.
- `HomeSuggestion.ranked` keeps a due note in the live task's project, carries its priority, and can
  apply read records when given a Mac (`mac:`, default nil, so nothing changes until Shell passes it).
- Home shows the lead note under "Up next", with the live task below it under "Live task".
- When data is missing Home says so: a pinned project with nothing found reads "Pinned · Nothing open
  found"; a failed task read reads "Your tasks did not load" and that Home cannot recommend without them.
- `ProjectInspection.swift` needed no change.

**Proof** (`KessikTests/AssistantTests.swift`, class `HomeLeadTests`; expected answers live only in
the test). Scoring: 1 tap when the first choice is right, 2 when the right row is lower on Home, 3 when
Home does not show it. The same calls Shell makes are used, with read records and pins.

| Set | Before | After | Recency-wins strawman (after run) |
|---|---|---|---|
| 16 frozen scenarios, alike titles | 5/16 irrelevant, 22 taps | 1/16, 17 taps | 11/16, 27 taps |
| 300 long mixed histories (seeds 1-300, 30 projects) | 180/300, 484 taps | 0/300, 300 taps | 247/300, 547 taps |
| 300 unseen histories (seeds 1001-1300, run once at the end) | not run | 1/300, 302 taps | 249/300, 550 taps |

Timings: scoring is 51-69 ms for the frozen set and 6-10 s for each history set; each focused
xcodebuild run took 36-72 s. Stretch target set after the baseline: at most 15/300; met. One tuning
candidate used of six; tuning stopped at the first verified target. The oracle had one tier-number bug
found on the first candidate run; it was fixed and the baseline was rerun with the fixed oracle before
the result above, so both rows use the same oracle.

**Left owed.** The one frozen miss: a failure the owner already opened is still suggested when no live
task exists, because `Shell.swift` (not owned here) calls `ranked` without the Mac. The fix is one
argument, `mac: mac.id`, in the `HomeSuggestion.ranked` call near Shell.swift:1164;
`testAReadResultIsNotSuggestedWhenTheMacIsKnown` shows it works. Not verified: the new "Up next" layout
on a device or in the screen walk; the oracle tiers follow the settled order and the existing live-task
order (failure, work, worker reply, review), which is a reading of the rule, not an owner decision.

### Audit fix round 1, 2026-12-15

- B1, found in audit: the `excluding` exemption let a waiting question through, so when the live task
  was a waiting question it came back under "Other projects". The exemption is now only a due note
  (raw priority 2). `testTheLiveTaskNeverAppearsInTheList` covers it, and the scoring harness now fails
  any frozen or history scenario that lists the live task again.
- N1: the history thresholds are tightened from 15 to 2 for both seed sets (observed 0 and 1).
- N2: the empty-state wording moved to `HomeLead.missing`; `testAFailedTaskReadIsNotShownAsAnEmptyList`
  fails if a failed read reads like an empty list.
- N3: when the list holds a due note from the live task's own project, its header reads
  "Also on your list" instead of "Other projects".
- Frozen scenarios, seeds and oracle are unchanged. Tuning budget: still 1 of 6 candidates used.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, effort not set at launch (row-163-build). Auditors: Opus 5.5, effort not set (row-163-audit, blocking: live waiting question listed twice), Opus 5.5, medium (row-163-audit-2, clean). Relay passes: 0. Fix rounds: 1.
- Verdict: clean after fix round 1. Open: the last frozen miss (an opened failure suggested with no live task) needs `mac: mac.id` at the HomeSuggestion.ranked call in Kessik/App/Shell.swift; Shell.swift belongs to open rows 73, 97 and 136, so it is a follow-up. The "Also on your list" header is view code checked by reading only.
- Not verified: the Up next layout on a device or in UITests.
