# Autopilot run 2026-12-16

## Run

- Start: 2026-12-16 02:29 EST. Sentinel: "kessik-autopilot-2026-12-16-heron".
- Predecessor: docs/incomplete/autopilot-2026-12-15 (its RUNDOWN.md stops at 22:32 EST; rows 169, 174, 179, 182-188 landed after it, by session e8f649, now idle).
- Coordinator: Opus 5.5, primary checkout /Users/zachshort/Developer/zach-short/kessik. Effort: session default (not observed).
- Timer: ScheduleWakeup available. Usage source: ~/.claude/usage/main.json (official, seven-day window only).
- Base: main. Patches and logs: /private/tmp/claude-503/s/342914871781/scratchpad/

## Request (owner, 2026-12-16 02:29 EST, summary; full text in the conversation)

Up to eight hours, standard usage limits. Make Kessik an intelligent, responsive, dependable assistant for managing development work from the phone. Priorities: conversational intelligence and context; starting, monitoring and directing tasks; answering worker questions from chat; reliable execution, recovery and verified completion; responsiveness; polish. Consider rows 128, 129, 140 and the dependencies that unlock 12, 13, 114, 117. Continue independent work. Reconcile old rows against the code before rebuilding. Keep approvals, mandatory reviews and holds. Exclude Mac/ (including Mac/Reach), active reservations, deployment and release. Optimize quality, then tokens, then time, then owner intervention. Keep the Kessik performance recorder untouched. Leave evidence to compare with the 2026-12-15 run.

## Caps

- End: 2026-12-16 10:29 EST.
- Usage: weekly 8% at 02:29 EST. Stop launches at 33% (25 points). Five-hour window: not reported, so no freeze reading; enforce time.
- Agents: 6 active, at most 4 builders. Heavy builds: xcode slot (iPhone 17) and xcode-sim2 slot (Kessik Gate 2, derived data DerivedData-kessik-gate2), one each.
- Fix rounds per row: 2. Builder questions per row: 3.
- Wake: 1800 s while agents run.

## Standing orders and settings

- Review by consequence (sweeps.md). Rows with "Deep review" get Fable 5.2 high review of the named path. UI-only rows land on gates (memory no-ui-audits). Every row: test-weakening check.
- No optional audit. No Deep build lifts (owner named no Deep row).
- Codex owns Mac/. Foreign uncommitted edits in the primary checkout (Shell.swift, ChatDrawer.swift, EditionTests.swift): left alone; rows needing them wait.
- `personal-config` shell function is broken (_project_run missing); claims run as `bun ~/Developer/zach-short/personal-config/src/cli.ts passoff claim <n>`.

## Dependency findings (02:40 EST)

- Rows 12, 13, 114, 117 wait on home-server 107, 108, 109, 210. Those wait on home-server 173, HELD until live proof P5 (owner: `make bridge-install`, `make assistant-install`, folder trust of ~/Developer/sandbox/jobs; finding F2 says trust may be per clone, item 230 DONE). Deployment is excluded from this run, so this chain cannot move without the owner.
- Row 128 deps (127, hs219, 113, 122): code on main (f672e1d, 1d8b890 lineage, 58494c9). Eligible.
- Row 140, 141: no waits. Eligible.

## Queue

| Row | Risk | Builder | Review | Status |
|---|---|---|---|---|
| 128 | Significant (answer routing) | Opus 5.5 medium | Deep (Fable 5.2 high) of the answer route | claimed 02:45 |
| 140 | Significant (reply send gate) | Opus 5.5 medium | Deep (Fable 5.2 high) | claimed 02:45 |
| 141 | Critical (sandbox escape) | Opus 5.5 medium, scope first | Deep (Fable 5.2 high) | claimed 02:45 |
| 129 | Standard UI | Sonnet 5.5 medium | gates (UI) | waits 128 |

## Agents

## Returns

## Judgment calls

## Owner decisions waiting

## Held

## Warnings
