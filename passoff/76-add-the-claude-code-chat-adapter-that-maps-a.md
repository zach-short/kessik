# 76. Add the Claude Code chat adapter that maps a channel to a Claude Code session on a chosen Mac

*Opened 2026-12-10, from design row P3 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane Z. Waits on 74, 60, 75.**

## Who you are and what to read first

You are the builder of item 76 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, the "Answers" section (answer 6, way (a)), section 5.7 (what a channel holds), section 6 (privacy notes), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `docs/agent-protocol.md` (item 74) and the close-out of item 75 (the client and the chat screen).
4. `Kessik/SSH/Tmux.swift` (how Kessik reads Claude session ids from pane pids and `~/.claude/sessions/<pid>.json`), `Kessik/Features/Terminal/ReaderTranscript.swift` (how a session transcript is read).
5. The Claude Code docs for headless use: print mode, output format, session resume and permission modes. Use Context7. If it is not present in your session, say so, and read the installed `claude --help` on a saved Mac (read only). Do not answer from memory.
6. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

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

Way (a) of answer 6: Claude Code on the user's own Mac, in their repos, over SSH, with no server to install. The adapter maps one channel's chat to one Claude Code session on the Mac the user chose, so the chat is a conversation with Claude Code in that repository. It is the answer for someone with no home agent at all.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Answer 6 (new owner's call 6, 15:09 EST): the public edition gets Chat too, with two ways to plug in an agent: (a) Claude Code on the user's own Mac, in their repos, over SSH, with no server to install; and (b) a small open agent protocol, published with Kessik, so a user can connect their own home agent the way Kessik Home connects to the mini. This replaces option (a) of section 5.5 ("public edition has no Chat"). The protocol carries no data off the user's machines by design.
- Way (a) needs no server on the Mac: only Claude Code that the user already has and has signed in to. Kessik never asks for a password or a token and never reads Claude Code's credentials. If Claude Code is not signed in on the Mac, the chat says so in one calm line and tells the user to sign in at the Mac.
- The adapter speaks to the chat screen through the same interface as the protocol client of item 75 (`send`, `conversation`, `turn`), so the chat screen does not know which kind of agent it talks to. It runs Claude Code in print mode with a structured output format on the chosen Mac, in the channel's repository folder, and resumes the same session for the next message.
- Permission prompts: a model never approves a permission prompt, and the adapter never passes a flag that skips permission checks. The default permission mode for a chat session is read only or plan style (the mode that cannot edit files or run commands); a user can turn on a mode that edits for one channel in that channel's settings. The mode names are those of the installed Claude Code; read them from the docs or `--help`, not from memory. If Claude Code asks for permission that the mode does not allow, the chat shows the request as text and the user answers at the Mac or in a terminal session. The chat has no approve button.
- A channel maps to one repository folder on one Mac and one Claude Code session id. Keep the mapping on the phone, in app settings, and never write to the repository to store it.
- Everything runs on the user's own Mac. Nothing goes to any server of Kessik. The adapter uses the one existing SSH layer, with quoting of every argument (no shell string made from user text).
- The public build excludes `Features/Assistant`; this adapter lives in `Kessik/Features/Agent/` and compiles in both editions.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Agent/ClaudeCodeAdapter.swift`
- `Kessik/Features/Agent/ClaudeCodeSession.swift`
- `Kessik/Features/Agent/ClaudeCodeSettingsView.swift`
- `KessikTests/ClaudeCodeAdapterTests.swift`

These are new files (the design names no paths for this row, so the names are the item's choice). The lane order is 74, 75, 76: this item waits on item 75 for that reason (the design lists items 74 and 60 only).

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the Claude Code docs (or `--help`) for print mode, the output format, how to resume a session, and the permission modes. Write the exact flags you will use in the close-out.
3. Build `ClaudeCodeSession`: the mapping from a channel to a Mac, a repository folder and a session id, saved in app settings.
4. Build `ClaudeCodeAdapter`: for one message, run Claude Code on the Mac over SSH in print mode with the structured output, in the repository folder, with the read-only mode by default, and resume the stored session id. Parse the structured output into chat messages and activity labels (a fixed set, never model text). Capture the new session id on the first message.
5. Handle the failures calmly: Claude Code not installed, not signed in, the folder missing, the Mac not reachable, an output that does not parse, a permission request the mode refuses. Each is one calm line in the chat, never a raw error.
6. Build `ClaudeCodeSettingsView`: choose the Mac and the folder for the channel (reuse the folder picker), show the permission mode in plain words, and offer the editing mode for this channel only after a plain confirmation that says what it allows.
7. Connect the adapter to the chat screen of item 75 as a second agent kind, behind the same capability check (its check is that Claude Code answers `--version` on the Mac).
8. Test with a fake SSH layer and recorded fixture outputs: first message captures a session id; second message resumes it; a refused permission shows as text with no button; a malformed output fails calmly; no argument is built by string join of user text. Run `scripts/check-public.sh` and the Kessik gate. Test once against a real Claude Code on a saved Mac in a scratch folder, read only mode, and record the result. Take screenshots of both editions.

## Ask before building

**Owner's call:** What is the default permission mode of a chat session? Recommendation: the read only or plan style mode, so a chat can read the repository and talk about it but cannot edit or run commands, and the user turns on editing for one channel when they want it. The other way is a mode that can edit by default, which makes a mistaken chat message able to change files. Either answer may be no. The item ships with the read only default until Zach answers.

## Not in scope, whoever asks

- The protocol document and the protocol client (items 74 and 75).
- Any flag or setting that skips permission checks, and any approve button in the chat.
- Running Claude Code as a job with a worktree and a gate: that is Kessik Home's bridge, not this adapter.
- A server that Kessik would run, and any access to Claude Code's credentials.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. Also run `scripts/check-public.sh` and make sure it passes, and make sure both the Kessik and KessikHome schemes build. Zach checks a chat with Claude Code in a scratch folder on a saved Mac.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
