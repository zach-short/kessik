# 199. Default job effort to Medium, with Low and High as choices

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator from the owner's decision 3 of 2026-12-16, which replaces item 195's fixed "high".*

**Model: Default (Opus 5.5). Lane C3. Waits on 195 (landed 7e6e737).**

## Owner decision

"Do not permanently hardcode High effort. Default to Medium until adaptive effort selection is available. Allow Low for simple work and High for genuinely difficult work. Preserve explicit user overrides."

## What is fixed

1. A bridge job starts at Medium unless something explicit says otherwise. `Bridge.jobEffort = "high"` is gone.
2. The job card offers Low, Medium and High before Approve, in one quiet control; the choice is the job's effort and goes into the signed start target.
3. An explicit effort the owner gave (in the chat request, carried on the job by the home agent, or chosen on the card) wins over the default, and the card shows it. If the home agent's job carries no effort field today, the card choice is the override and the missing field is reported as a home-server follow-up.
4. Nothing picks High on its own. The adaptive selection is a later item.

## Files it owns

Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Assistant/JobStart.swift, Kessik/Features/Assistant/ChatCardView.swift, KessikTests/ChatCardTests.swift

## Done when

The Kessik gates are green. Tests: no choice gives "medium" in the start payload and the signed target; each choice gives its own; an explicit effort on the job wins; the OFF (tmux) path is unchanged. Mutants: the default back to "high", the choice dropped from the target, each fail a test.

## Close-out, 2026-12-16

Branch row-199-build, built on b9a3bca. Not landed.

What was present. On main every bridge job signed `effort: "high"` (AssistantModels.swift:868 `Bridge.jobEffort = "high"`, used at JobStart.swift:376). Baseline: 0 of the 3 levels reachable from a chat job; every bridge start High. The home agent already carries an effort on every job (home-server item 201): `handoffs.effort TEXT NOT NULL DEFAULT 'medium'` (agent/assistant/store.py:164-166, EFFORTS at :189), `card-approve` edits and the `card-edit` verb accept `effort` (jobs.py:122-123, 139-163), and `jobs.spec` returns it (jobs.py:167-171). So no home-server follow-up is needed for the field. The tmux path passes no effort at all (JobStart.jobOptions), unchanged here.

What changed (owned files only).
1. `Assistant.Card.effort` and `Assistant.JobSpec.effort` (optional; an agent before item 201 sends none).
2. `Bridge.jobEffort` is now "medium", the default only. `Bridge.jobEffort(for:)` gives the job's own level, else Medium; the bridge start signs that. An effort outside `startEfforts` stops the start before anything is signed; it is never swapped for Medium. Nothing picks High.
3. `JobStart.reviewed` refuses a job whose effort differs from the level the card showed (or the `effort` edit), so an explicit level cannot be dropped between card and signed start.
4. `JobEffortChoice` (the three levels, the card's own Extra high or Max kept as a fourth, the `card-edit` payload; none for a board row, a started card or no change) and `JobEffortControl` (ChatCardView.swift): Effort, then Low, Medium, High capsules, the selected one raised; they stack at accessibility sizes.

Evidence. `JobEffortTests` (KessikTests/ChatCardTests.swift), 9 tests: no level gives "medium" in the preview, the start and the signed target; each of Low, Medium, High gives its own; "max" on the job wins and "turbo", "" and "High" stop the start with nothing signed; the tmux transcript equals main's SHA-256 (c628aba0...) at nil, low, high and max; the app's target for each level equals the hex the bridge's own `target` (bridge/start.py:458-467, imported read-only) printed. Mutants: default back to "high": 6 failures; the start using the default instead of the job's level: 14 failures; effort left out of the target body: 7 failures. Gates: xcodegen, check-public clean, Kessik Home 693 tests 0 failures 1 skipped (105 s), Kessik build succeeded, git diff --check clean. Renders (ImageRenderer in the test, not a simulator screenshot): /private/tmp/claude-503/s/342914871781/scratchpad/199/199-control-default.png, -ax5.png, -default-high.png, -ax5-max.png.

Round 2 (the coordinator gave this row HandoffCardView.swift and AssistantLink.swift, board 4331024; rebased on main 4331024, board commits only).
1. `HandoffCardView` mounts `JobEffortControl` on a proposed card, under the tier line and above Approve. A tap calls `JobEffortChoice.send`: `card-edit <id> {"effort": level}` through `assistant.call` with the existing `JobFollow.CardReply` (so AssistantLink.swift needed no change), and the card shows the returned card (`read`). Approve is disabled while the edit is in flight, and the control while Approve runs. A reply that is not this card, still proposed, at the chosen level, or an error, keeps the old level and shows one quiet line ("Effort not changed. It stays Medium."). A board-row or started card makes no call; a board row shows "Effort: Medium" as a line.
2. The chat's copy of the card is only reloaded after Approve, so a confirmed level is kept by card number (`JobEffortChoice.confirmed`) and `JobStart.reviewed` takes it over the chat's older copy: after High is confirmed, a job at Medium is refused. ChatView.swift is unchanged.
3. Tests: 3 more in `JobEffortTests` (12 total): the tap sends card-edit with only the level and reads the reply; five failure replies (error, none, wrong level, other card, not proposed) keep Low and say so; no call for the shown level, a started card or a board row. Mutant: accepting a reply without checking its level gave 2 failures.
4. Simulator screenshots of the real card (fixture `handoffCard`, lane 2, `-appearance` for light and dark): /private/tmp/claude-503/s/342914871781/scratchpad/199/199-card-light-default.png, 199-card-light-ax5.png, 199-card-dark-default.png, 199-card-dark-ax5.png. Medium selected; at AX5 the capsules stack and nothing is cut.
5. Gates: check-public clean, git diff --check clean, Kessik Home 696 tests 0 failures 1 skipped (92 s), Kessik build succeeded.

What is left owed.
1. Not verified: a live card-edit against the home agent and a live start through the bridge (bridge starts stay off by default). The tap path is tested against a fake reply only.
2. The confirmed level is kept by card number in memory, not by Mac: a card with the same number on another Mac after a choice would be refused at Approve (a safe refusal, never a wrong level). It is cleared on app restart.

Polish (991019b). The card's summary line "sample-app · Opus · Default" named the worker tier (Assistant.tiers: Default runs Opus), not the effort, but it read as a level next to the control. It now reads "sample-app · Opus · Default tier" (`HandoffCardView.summary`); test `testTheCardsSummaryNamesTheTierAndNoEffort`. Screenshot: /private/tmp/claude-503/s/342914871781/scratchpad/199/199-card-light-default-polish.png.

Sign-off, 2026-12-16. Builder: Opus 5.5 medium (2cd213e, rebased 90e3e6f, da82edd, 3a5212f, polish 991019b). Review: standard risk; builder evidence (byte match with start.py's target, 3 mutants plus 1 on the tap path, screenshots at default and largest size in light and dark) and a coordinator check of the screenshots. Owner decision 3 of 2026-12-16 applied: default Medium, Low and High on the card, an explicit level kept, nothing picks High on its own. test-weakening.py: none. Not verified: a live card-edit against the home agent and a live bridge start (bridge starts stay off).
