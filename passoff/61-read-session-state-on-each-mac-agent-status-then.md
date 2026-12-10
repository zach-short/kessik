# 61. Read session state on each Mac: agent-status, then the pane fallback

*Opened 2026-12-10, from design row D3 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane U. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 61 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 3 (the session rows), section 5.6 (where the state comes from), section 9, and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/SSH/Tmux.swift` (the `tmux ls` list and the pane pid to Claude session id map, around lines 40 to 68), `Kessik/Models/Models.swift` (around lines 194 to 215: the session model and the saved Macs), and `Kessik/Features/Terminal/ScreenWatch*` (the test for a Claude Code menu).
4. `/Users/zachshort/Developer/home-server/bridge/sessions.py` (how the bridge reads agent-status files; read only).
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

A session row today shows only a name, a path and a window count. The new Sessions sheet (item 62) groups sessions by state: Needs input, Working, Your turn. This item reads that state, per session, on each Mac. It is the data half; the sheet is item 62.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Where the state comes from, in order (section 5.6): 1) agent-status files on the Mac, `~/.cache/agent-status/<session id>.json`, with `state` busy, waiting or done, `cwd` and `pids` (busy is Working, waiting is Needs input, done is Your turn). The pane pid finds the Claude session id the way archive does today (`Tmux.swift` lines 40 to 68). 2) When a Mac has no agent-status (the public edition or a fresh Mac): the last screen lines of the pane through `tmux capture-pane`; a Claude Code menu (the same test as `ScreenWatch`) is Needs input; otherwise the row goes to Your turn with no badge. 3) Jobs from the bridge add the Ready for review badge and the job title (item 62 adds that; this item leaves a field for it).
- Not verified (design section 9): the pane fallback, and that agent-status writes a file for every Claude session on the MacBook and not only on this Mac. You check both read-only, over SSH to the saved Macs, and report what you found. Do not change anything on a Mac.
- Treat everything read from a Mac as hostile text: cap the file size, refuse a symbolic link, accept only the three state words, ignore unknown keys, and never use a value from a file as a command or a path.
- A Mac that does not answer yields no sessions and a short reason, never an error that stops the other Macs (item 62 shows it as one muted line).
- Session states show the short Mac name only, never a host or an address.
- `Models.swift` is also named by row 26 (lane H). The two never run at the same time. `Tmux.swift` and `Models.swift` compile in the public edition, so nothing here may depend on the Assistant or the bridge.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/SSH/Tmux.swift`
- `Kessik/Models/Models.swift`
- `Kessik/SSH/SessionState.swift`
- `KessikTests/SessionStateTests.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read `Tmux.swift` and `Models.swift` around the session list, then read the Mac list (`SavedMac` or the equivalent) to see how one SSH command per Mac is made.
3. Define the state model in `SessionState.swift`: `SessionState` (needsInput, working, yourTurn, shell, unknown), its source (agentStatus, pane, none) and the parse of one agent-status file.
4. Write the parser for an agent-status file. Cap the size (for example 16 KB), reject a link, and reject any state word that is not busy, waiting or done.
5. Write one short SSH command per Mac that lists the status files and reads them with a size cap, and joins them to the tmux sessions by pane pid. Add the pane fallback as a second command used only when a Mac has no agent-status folder.
6. Add the state to the session model in `Models.swift` without breaking the existing archive code.
7. Check on a live Mac (read-only): that a running Claude session writes a status file, what the fallback sees in a menu, and the same on the MacBook if it is saved. Record the result in the close-out under "Not verified now verified".
8. Add `SessionStateTests` with fixture files: busy, waiting, done, a missing file, a link and an oversized file; plus a fixture pane text with a menu and without. Tests use synthetic data only.

## Ask before building

Nothing. The design is settled and no owner's call applies. If the live check on the MacBook shows that agent-status files are missing there, stop and say so in the hand-back: the fix is a claude-home row, not this one.

## Not in scope, whoever asks

- The Sessions sheet, the groups, the Computers card and Add a Mac (item 62).
- Cloud sessions (answer 4: your Macs only).
- Any change on a Mac, and any change to agent-status itself (it belongs to claude-home).
- The Ready for review badge's source (item 62 reads jobs from the bridge).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

The design's gate for this row: the Kessik gate, and parser tests with fixture files for busy, waiting, done, missing file, a link and an oversized file. No screenshots are needed (no screen changes); say so in the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

Done on 2026-12-10 by Default (Opus 5.5), the tier the item names, on branch `row-61-build`. Not merged and not pushed: the board runner lands it.

### What changed and why

- `Kessik/SSH/SessionState.swift` (new). The state model: `SessionState` (needsInput, working, yourTurn, shell, unknown), `SessionStateSource` (agentStatus, pane, none) and `SessionStatus`, which also holds `jobTitle` and `readyForReview` as empty fields for item 62. `AgentStatus` parses one agent-status file: at most 16 KB, a link is refused (`O_NOFOLLOW`), anything but a plain file is refused, only busy, waiting and done are accepted, unknown keys are ignored, and a wrong type on any key but `state` drops that key, not the file. `SessionStateReader` parses the command output, joins it to the tmux sessions, and reads one Mac: a failure gives `MacSessions.Outcome.notReachable` with a fixed reason ("did not answer"), never the error text, which can hold an address. The result names the Mac by its saved name only.
- `Kessik/SSH/Tmux.swift`. Two commands. `sessionStateCommand` lists the sessions, every pane (pid, active flag, foreground command), the Claude session id of each pane pid from `~/.claude/sessions/<pid>.json` (the archive method), and each agent-status file as base64, at most 200 files, each cut at 16 KB plus one byte so the app can tell an oversized file. `paneScreenCommand` reads the visible screen of each session's active pane, the last 32 KB, and runs only when the first command reports no agent-status folder. Both scripts are read-only and hold no interpolation. The `tmux ls` line parser moved into `Tmux.session(fromListLine:home:)` so both lists share it; `parseList` behaves as before.
- `Kessik/Models/Models.swift`. `TmuxSession` gains `status: SessionStatus = .unknown`. The default keeps every existing initializer and the archive code unchanged.
- `KessikTests/SessionStateTests.swift` (new), 20 tests, synthetic data only. Fixture files written to a temporary folder: busy, waiting, done, a missing file, a link, an oversized file, a folder. Also: bad state words, unknown keys and bad types, session id checks, the join, hostile command lines, no tmux, the pane fallback with a menu and without, a Mac that does not answer, and that the pane command runs only without agent-status.

### The join

A session's panes are matched to agent-status files in two ways: the pane pid's Claude session id names the file, or the pane pid is in the file's `pids` list. The second way is needed: on the live Mac, Claude often runs under a shell or a helper, so the pane pid is a parent of the Claude pid and `~/.claude/sessions/<pane pid>.json` does not exist; agent-status lists the Claude pid and its parents. After fix round 1, the Mac sends only files whose `agent` pid still runs, and the `pids` way also needs the pane's foreground command to be Claude. When a session has more than one matched pane, the state that most needs a person wins (needs input, then working, then your turn). A Claude pane with no file is unknown; a pane that is not Claude is a shell. In the fallback, a pane that is not Claude is a shell before any menu test (fix round 1). For a Claude pane, a Claude Code menu (`ClaudeMenu`, the same test as `ScreenWatch`) or the folder trust question is Needs input; any other Claude pane is Your turn with no badge, as the design says.

### Not verified now verified

- agent-status on the Mac mini: verified, read-only. Every running Claude process (5 of 5) had a status file, matched by its pid in `pids`, and every `~/.claude/sessions` file of a live process named a session id with a status file. Real files hold `session`, `state`, `time` (seconds since 1970), `cwd`, `pids` (the Claude pid and two parents) and `agent`. Stale files of ended sessions stay in the folder. The first build did not guard against them: agent-status keeps up to 12 parent pids and removes a file only at a clean session end, so after a crash a shell pid could stay in an old file. Fix round 1 handles this (below).
- The pane fallback: verified on a throwaway tmux server with a temporary HOME and its own socket folder, not on a real Claude session (the rules for this build forbid reading the owner's tmux sessions, and a real `claude` needs a login). Both scripts ran under `/bin/sh` on macOS. The state command skipped a link, sent an oversized file at 16385 bytes, and reported the folder marker; with the folder gone it reported the no-folder marker. The pane command returned the menu lines of a pane that drew a numbered menu with an "Esc to cancel" hint, and the prompt of a shell pane. The server was killed after the check.
- agent-status on the MacBook: still not verified. The tailnet name did not resolve from the mini, and the tailnet address failed host key verification. Adding a host key is a change on this Mac's SSH configuration, so the check stopped there.

### Gate

`xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`: exit 65, 317 tests, 1 failure, `ImageUploadTests.testOtherImagesBecomeJPEG` only. All 20 `SessionStateTests` pass. No screenshots: no screen changed.

### Still owed

- The MacBook check: from a machine that knows its host key, run read-only: does `~/.cache/agent-status` exist, and does each live Claude process have a file with its pid in `pids`. If files are missing, the fix is a claude-home row, not this one.
- The fallback on a real Claude Code session: one look at `tmux capture-pane -p` while a real permission menu is open, to confirm the menu test matches it as it matches the live terminal.
- Item 62 calls `SessionStateReader.read(mac:run:)` once per saved Mac, sets `jobTitle` and `readyForReview` from the bridge, and draws the groups. Nothing calls the reader yet.
- A possible follow-up, not built because the design says otherwise: in the fallback, Claude Code shows "esc to interrupt" while it works, which could mark Working instead of Your turn.

### Fix round 1, 2026-12-10

The audit found one blocking finding and four that do not block.

- Blocking, stale files: the state command now reads each file's `agent` pid, passes it only through a `case` filter for a number (not 0 or 1), and sends the file only when `kill -0` says that pid runs (`kill -0` sends no signal). A file with a dead, missing or non-numeric `agent` is dropped on the Mac. In the app, the `pids` way of the join also needs the pane's foreground command to look like Claude, so a shell pid in an old file's parent list takes no state. New tests: a stale file gives no state and the live one matches; a shell pane whose pid is in a file is a shell, not Working; the script runs the number filter, then `kill -0`, then the count. Checked on a throwaway tmux server: of a live file, a dead agent pid, a non-numeric agent and no agent key, only the live file was sent.
- The fallback: a pane that is not Claude is a shell before the menu test, so a shell that prints a numbered list is not Needs input. New test.
- The 200-file cap: stale files are dropped before the count, so the cap counts live files only. The script comment says so.
- Open notes for item 62, not changed here: (4) the command output has no total cap in the app beyond 2000 lines and the per-file caps; item 62 may cap the whole output when it calls the reader. (5) `TmuxSession` is `Hashable` with `status` in it, so a state change makes a different value; item 62 should key its lists by `id` (the name), not by the whole value.

Sign-off, 2026-12-10: builder Opus 5.5, auditors Opus 5.5 (two separate worktrees), branch row-61-build, relay passes 0, fix rounds 1 (stale agent-status files, blocking, fixed). Fixed after audit 2: fallback decides Claude per pane (B), session-id way requires a Claude pane (C); gate run again. Open findings: (A) the agent-status writer reuses a cached .pids file after a crash, so a resumed session can show Unknown; the fix is in claude-home: check the cached agent pid before reuse (open); (4) no total output cap beyond 2000 lines and the per-file caps (open); (5) TmuxSession is Hashable with status, so item 62 keys its lists by id (open); MacBook agent-status not verified (open).
