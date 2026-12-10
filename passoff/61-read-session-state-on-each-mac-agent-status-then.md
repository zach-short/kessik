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
