# Study data for this run (wk and /autopilot)

Zach asked on 2026-12-10 00:28 EST that this run be a study of wk and /autopilot. This file says
what the run records, where, and how to read it later. Nothing here changes how a row is built.

## Files

- `timeline.csv` in this folder: one line for each event, written when the event happens.
  Columns: `time` (absolute, with zone, from `date`), `phase` (phase1, phase2, build, land,
  report), `row` (board and row, such as `kessik-7` or `home-3`, or `-`), `event`, `agent_role`
  (research, writer, builder, auditor, decider, relay, deep-review, orchestrator), `model`,
  `agent_id`, `detail`.
- `STATE.md`: the run's record. Its **Readings** section has the usage and context reading on
  every wake. Its **Owner** section has every message Zach typed, with times.
- `agents.csv` in this folder: one line for each finished agent, from the task notification:
  agent id, role, row, model, start, end, wall minutes, total tokens and tool uses where the
  notification reports them, and the result (finished, relayed, failed, stopped).
- `gates.csv` in this folder: one line for each gate run that a report shows: row, where (builder,
  auditor, land, main), command, result, and the duration where the output shows it.

## Events in timeline.csv

`launch`, `return`, `relay`, `audit-launch`, `audit-return`, `fix-round`, `decide`, `land`,
`push`, `hold`, `wake`, `freeze`, `resume`, `compaction`.

## wk

wk is not on for Kessik or home-server tonight (no `~/.wk/kessik.toml` or
`~/.wk/home-server.toml`), so worktrees there come from the Agent tool's own isolation. Where a
row changes wk itself, or a repository where wk is on, the run records `wk stats` before and
after in this folder as `wk-stats-<repo>-<time>.txt`. The morning report says how a later run can
turn wk on, so a second study can compare the two.

## Questions this data can answer later

- Time from launch to land for each row, by tier and by model.
- How long the audit and each fix round add.
- How many rows relayed, and where agents ran out of budget.
- Usage points spent for each landed row.
- Owner attention: messages and minutes per landed row.
- Wait time: rows that sat runnable while the agent cap was full.

## Data quality note (2026-12-10 01:21 EST)

Between 01:15 and 01:21 EST some times were typed by the orchestrator instead of read from `date`. They are within a few minutes, but some are later than the true time. Treat these entries as approximate: agents.csv rows for ab88989f593f46c7a (start, end), a15aa3edcc2940af9 builder-land (start 01:24), a69016f288546310c builder-fix1 (start 01:27); timeline.csv lines with 01:20 and 01:21 for kessik-3 audit-return and land, and 01:27 for the kessik-14 push; STATE.md Reports lines dated 01:17, 01:20, 01:24 and 01:27. The task notifications give exact durations (`duration_ms`), which agents.csv carries in wall_min. From here on every time is read from `date`.


## Note added after the run

The run ended near 06:00 EST, long before its 10:25 end time, with 19 of the 58 percent budget used. Most open rows waited on home row 106, so when 106 held after its fix rounds, the board had almost nothing runnable. The first real-device test after the run found a defect the simulator could not show (a Mac with password logins off). Both are worth a question in the study: how a board's dependency shape limits an unattended run, and what a simulator-only check misses.
