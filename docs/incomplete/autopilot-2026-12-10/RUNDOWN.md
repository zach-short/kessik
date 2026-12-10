# Rundown, autopilot 2026-12-10

Ended 2026-12-10 05:19 EST. The full report for Zach is docs/design/overnight-report-2026-12-10.md. STATE.md is the record of the run, and STUDY.md with timeline.csv, agents.csv and gates.csv is the study data.

## Rows

Landed: Kessik 3 (claude-home), 4 (library), 11, 14, 15, 16, 17, 20, 22, 24, 25, 27; home-server 101, 102, 105, 131, 156, 157.

Held: home-server 106 (third blocking Deep finding, .git/commondir; branch row-106-build at 51954ae), Kessik 36 (blocking Deep finding the phone cannot close, skip-worktree; branch row-36-build at e899a00), home-server 130 (Deep canary), Kessik 26 (Apple's answer), Kessik 28 and home-server 128 (Zach's API key), Kessik 29 (Developer ID). Every other open row waits on 106, 36 or a later row.

## Worktrees kept (each holds commits main does not hold)

Kessik:
- agent-a054e94161b0fce34 [row-16-audit]
- agent-a1aec486d9be55fcc [row-36-audit]
- agent-a2b41f97296910e1b [row-22-audit]
- agent-a4988ea7f98a47348 [row-16-audit-2]
- agent-a50943864602c0d22 [row-36-build]
- agent-a5f73c56bd82f8198 [row-36-audit-2]
- agent-a62686dd20da7fc89 [row-22-audit-2]
- agent-a8bdba57338f0c5b4 [row-16-audit-3]
- agent-ad2d588a03c5961f4 [row-16-build]

home-server:
- home-server-row-106 [row-106-build]
- home-server-row-106-audit [row-106-audit]

## Readings

Weekly usage went from 8 percent at the start to 19 percent (cap 58 percent). Launches stopped because no row was runnable, not because of a cap.
