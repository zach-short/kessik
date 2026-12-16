# 189. Make Home show the real state at once: no empty flash, true ages, the overnight digest

*Opened 2026-12-16 by the autopilot coordinator, from four defects that rows 163, 168 and 178 found on 2026-12-15 and a read-only check confirmed on main at 721da94.*

**Model: Default (Opus 5.5). Lane DN. Waits on nothing.**

> **Claimed `IN FLIGHT` 2026-12-16.**

## Why this exists

Home is the first thing the owner sees on the phone. Today it can show the wrong thing for a moment on every read, and it hides what happened overnight.

1. Empty flash. At the start of each read, `loadTaskBadge` in Kessik/App/Shell.swift (about lines 1048-1049) clears `suggestions` and, at Home, sets `focusTask = nil`. Home then gets `item: nil` (Shell.swift:690-691), `HomeRead.judge` returns `.empty` while the link is up and the read is not done (TideHome.swift:159), and Home shows "What is on your mind?" (TideHome.swift:107, 174) although a task waits.
2. Age. `HomeKept.update` keeps the old `at` while the item is unchanged (TideHome.swift:122), and "Last read ... ago" (TideHome.swift:548) counts from when Home first saw the item, not from the last successful read.
3. Mac. Shell passes `HomeSuggestion.ranked` no `mac:` (Shell.swift:1151), so the "already opened" filter of row 163 (TideHome.swift:40) never applies.
4. Digest. The "Since your last visit" digest of row 168 (TaskDigest, TasksView.swift:665, 876) shows only in Tasks, never on Home.

## What is fixed

- During a read, Home keeps showing the last known state (or a quiet reading state on the first read), never the empty state while a task is known to wait. The empty state shows only after a completed read that found nothing.
- Every age on Home is true to the last successful read, and says so when a read failed.
- The ranked suggestions get the Mac's id.
- When the owner opens Home after time away and there is something they missed, Home shows a short digest line that opens the full digest, without pushing down the waiting task.

## Files it owns

Kessik/Features/Assistant/TideHome.swift, Kessik/App/Shell.swift, KessikTests/TaskUITests.swift (tests go there: a new test file needs project.yml, which row 128 owns). Reading TasksView.swift for the digest is fine; edit it only if the digest model must move, and then stop and report first.

## Done when

The Kessik gates are green. A state test drives the read sequence (known waiting task, read starts, read ends with the same task; first launch; read fails) and records what Home shows at each step: on main it shows the empty state at least once with a waiting task; after the change, zero times. Mutants that restore the clear-at-start or the stale age fail tests. Not in scope: the More fold of the drawer (an uncommitted edit in the primary checkout, the owner's call).
