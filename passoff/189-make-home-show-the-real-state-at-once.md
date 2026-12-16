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

## Close-out, 2026-12-16

**What changed and why.**
- `TideHome.swift`: new `HomeFeed`, the state Shell has read for Home, kept across reads. A read keeps
  the last known task and suggestions; only another account (or the assistant turned off) starts
  again. A failed read or a dropped link keeps the task, which Home labels old with the time of the
  last good read. `HomeRead.judge` takes `reading`, `readAt` and `now` (defaults keep item 178's
  answers): the empty state needs a finished read; a task read more than 60 s ago, while a new read
  runs, reads "Last read X ago · checking now" with its Open task button kept; ages count from the
  last good read; a kept task older than a read that found nothing is not shown. `HomeKept.update`
  takes `readAt`, so the kept time follows the last read, and a read that found nothing drops it.
  `HomeFeed.suggest` requires the Mac's id (item 163's "already opened" filter now applies).
  `HomeFeed.observe` builds item 168's `TaskDigest` from the same jobs read, unchanged rules; Home
  shows one line under the task ("Since your last visit, N hours ago" and the digest summary) only
  with a recorded last visit and something new besides the task on screen. It opens Tasks (the full
  digest) and stays away for the rest of the visit; the next visit (app back from background) has
  its own.
- `Shell.swift`: the three Home `@State` values became one `feed`; `loadTaskBadge` calls
  begin/found/ranked/fail/stop instead of clearing; the TideHome call passes the feed and
  `openDigest`; leaving the foreground ends the digest visit. `ShellPlace` and the drawer untouched.
- `TaskUITests.swift`: `HomeStateTests` (7 tests).

**Measured** (frozen set: 10 sequences, 66 steps, rules computed from the events only). Main's
Shell steps, transcribed into `MainShell` and first run against main's code at 658cbf8: 27 wrong
steps, 10 steps showing "What is on your mind?" with a task waiting, 37 rule breaks. After: 0, 0,
0. Unseen: seeds 1-300, 10,280 steps, 0 broken. Item 178's StaleReadTests unchanged: 0 of 58.
Mutants in the real source: clear at start (13 wrong steps, 2 flashes, 1,430 unseen breaks; also the
hardest-case test), age from the first sighting (1 wrong step, 771 unseen breaks), Mac id dropped
(testSuggestionsKnowTheMac fails). In-test mutants score worse too.

**Hardest case** (task waits, app away, slow read fails, next read finds it finished): never empty;
during the read "Last read 10 hours ago · checking now"; on failure old with that same age; then the
finished task, live.

**Left owed.** On-device look of the digest line and the "checking now" label: checked by reading
only, no UI test. The digest's last visit is shared by two logins on one Mac (item 168's note).
Suggestions from before stay in view during a read (by design: never emptier); they carry no age.

Sign-off, 2026-12-16. Builder: Opus 5.5 (Default, board tier), effort medium, branch row-189-build, commit abbed82, no relay, no fix rounds. Risk: standard (Home display state). Review: builder evidence plus the coordinator's check; no independent auditor (standard risk). test-weakening.py: none. Gates at abbed82: Kessik Home 582 tests, 1 skipped, 0 failures; Kessik build ok; check-public clean (generic half); diff --check clean. Not verified: the digest line and the checking-now label on a device.
