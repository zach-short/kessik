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

What is left owed (the card's control is not mounted).
1. The job card is `HandoffCardView` (Kessik/Features/Assistant/HandoffCardView.swift), which this row does not own. Follow-up, one file: under the task of a proposed card, `JobEffortControl(card: current, busy: busy || approving) { effort in ... }` whose action calls `assistant.call(AssistantReply.CardOnly.self, to: mac, user: user, JobEffortChoice.verb, [card.id], payload: JobEffortChoice.edit(current, to: effort))` and sets `read` from the reply (the view already holds `assistant`, `store` and `user`). The reply type `{card: Card}` belongs in AssistantLink.swift (also not owned). Approve then needs no change: the home agent's spec carries the chosen level and `reviewed` checks it. ChatView.swift (held by 196) need not change.
2. Until then the owner gets Medium (or the level the home agent holds) on every bridge job, and cannot pick Low or High from the card.
3. Not verified: a live start through the bridge (bridge starts stay off by default), and the control on the real card in the simulator.
