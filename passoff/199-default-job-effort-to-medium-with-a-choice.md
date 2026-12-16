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
