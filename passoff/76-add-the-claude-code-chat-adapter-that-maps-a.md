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

## Close-out, 2026-12-10

**Done when:** a channel's chat can talk with Claude Code in a chosen folder on a chosen Mac, through the item 75 client and chat screen, in the read only mode by default, with tests against a fake SSH layer. **Model:** Default (Opus 5.5). **Branch:** row-76-build. Two audit rounds (Opus, separate worktrees): no injection, no permission bypass, the data gate holds; the non-blocking findings of both rounds are fixed below.

**Owner's call (default permission mode): not answered.** The item ships with the read only default (`plan`). The default is one constant, `ClaudeCodeDefaults.mode` in `ClaudeCodeSession.swift`, with a comment that it waits for the owner's call. No step ships an editing default. Board runner's answers for this round: the default stays read only; the edits mode uses `--restricted`.

**Docs.** Context7 was not present in this session. The flags come from the installed `claude --help`, version 2.1.341 (Claude Code), read only on this Mac. The flags used, each a separate argument:

    claude -p --output-format stream-json --verbose --permission-mode plan|acceptEdits
           --permission-prompts none --setting-sources user --strict-mcp-config --restricted
           --disable-slash-commands [--resume <session uuid>] -- <message>

- `-p` is print mode. With `-p` Claude Code skips its folder trust question, so a cloned repository's own settings would apply. `--setting-sources user` loads no project or local settings (no project hooks, no project allow rules), and `--strict-mcp-config` loads no MCP server at all (none is given with `--mcp-config`).
- `--restricted` takes away the tools that run commands or code (Bash and the others) and WebFetch, ignores the user, project and local settings files, confines the file tools to the working folder and refuses `bypassPermissions`. Every run has it, in both modes: in the read only mode it removes any doubt that a user allow rule could run a command.
- `--output-format stream-json` (with `--verbose`) gives one JSON event per line. The adapter reads the newest tool name while a run works and the one `"type":"result"` event at the end (`result`, `is_error`, `session_id`, `permission_denials`, `startup_failure_reason`). The result event is not always the last line: a `task_summary` event follows it.
- `--permission-mode` choices in 2.1.341: acceptEdits, auto, bypassPermissions, manual, dontAsk, plan. The adapter knows only `plan` (read only) and `acceptEdits` (edits). `ClaudeCodeMode` has no other case, so no code path can build another mode.
- `--permission-prompts none`: anything that would prompt is refused at once. The run never waits for an answer, and the chat never approves.
- `--resume <uuid>` continues the session; in print mode the session id stays the same. A missing session gives `startup_failure_reason: "resume_target_not_found"`.
- `--` ends the options. The message goes to the Mac as base64 (letters, digits, `+`, `/`, `=` only) and is decoded there with `base64 -d` into one argument, `"$m"`, after `--`. No length or character of the text can break the SSH command, and a message that starts with a dash is never read as a flag.
- Never passed: `--dangerously-skip-permissions`, `--allow-dangerously-skip-permissions`, `bypassPermissions`, `dontAsk`, `auto`, `--permission-prompt-tool`, `--allowedTools`, `--settings`. A test checks this for both modes.

**What changed and why.** Three new files in `Kessik/Features/Agent/`, compiled into both editions, one test file, and the hooks in item 75's `AgentChatView.swift` (item 75 has landed and no row in flight owns that file; the coordinator cleared the edit). No Shell.swift change.

- `ClaudeCodeSession.swift`: `ClaudeCodeMode` (two cases), `ClaudeCodeDefaults.mode` (the one constant), `ClaudeCodeChannel` (channel id, saved Mac, login user, folder, session id, mode, the pending run and its start time, the run whose answer was read) and `ClaudeCodeStore` (the mapping in UserDefaults on the phone, by channel id; the public edition has one chat, `main`). A session id is kept only when it is a UUID. A folder is kept only when it is an absolute path on one line with no `..` part. Nothing is written to the repository.
- `ClaudeCodeAdapter.swift`: `ClaudeCodeAdapter` is an `AgentTransport`. It answers the chat verbs of the protocol itself (hello, health, convs, conv, send, turn), so item 75's `AgentClient` and `AgentChatView` work with it unchanged: the same request grammar, caps, verbatim text, reconnect check and Chat gate. It does not copy them. Its SSH layer is item 75's `SSHAgentTransport` on the saved Mac's own login (host key check, 20 second timeout, output caps). The capability check of this kind is `claude --version` plus "the folder exists".
- One message is one detached run: `send` starts Claude Code with `nohup` in a 0700 run folder under the user's own temporary folder (`getconf DARWIN_USER_TEMP_DIR`), never the repository, and returns at once; `turn` polls it. A watchdog on the Mac stops a run after 30 minutes and marks it, and the chat says so in one line. The start command refuses (busy) when a run of the same session still works on the Mac, and removes run folders older than a day. The poll reads only marker lines, the newest tool name (mapped to the fixed activity label set, never shown), a count of sign-in words in the error stream (never the text), and the result line. It does not remove the run folder: a lost reply can be read again, and the next command removes the folder of a run whose answer was read.
- The pending run (id and start time) is saved in the channel, not only in the adapter. A new adapter (the chat came back, a relaunch) follows it as a running turn, and `AgentChatModel` follows a running turn it finds on connect, with sending held until it ends. A second run on the same session never starts while one runs, on the phone or on the Mac.
- The first answer's `session_id` is saved; the next message resumes it; New chat starts a new session. `ClaudeCodeCommand` builds every command as a fixed form with `Tmux.quote` on every value, run through the Mac's login shell as `Tmux.startDetachedCommand` does. The hello data statement says `leaves_machine: true`, with a note that Claude Code sends the messages and the files it reads to Anthropic under the user's own account, so the item 75 gate asks the user to confirm before Chat turns on.
- Failures are one calm line each (`ClaudeCodeLines`): not installed, not signed in (from the run's own result or a sign-in word count; Kessik never reads Claude Code's credentials), folder missing, Mac not reachable (item 75's SSH message), output that does not parse, session not found, a run that failed, a run that is gone, a run stopped after 30 minutes. The text of Claude Code's errors is never shown. A permission request the mode refused shows as an assistant message in Kessik's own words, with the tool name only when it is a plain identifier. The turn has no choices, so the chat shows no chip and no button.
- `ClaudeCodeSettingsView.swift`: choose the Mac and the folder (the existing `FolderPicker`), see the mode in plain words, check Claude Code, see the data statement, confirm, turn on Chat (through `AgentChatModel.adopt`). It reads and writes the model's own injected defaults. "Allow edits in this chat" turns on `acceptEdits` for this channel only, after a confirmation that says a message can then change files in the folder without asking, that it still cannot run commands, and that any other request needing permission is refused. Turning edits off needs no confirmation. Saved state: Start a new session, Check again, Remove Claude Code. The mode words are exact: read only "cannot change files in this folder or run commands" and "may write its plan to its own plans folder on the Mac" (plan mode writes its plan under `~/.claude/plans`).
- `AgentChatView.swift` (hooks): `liveTransport(mac:user:defaults:)` returns the Claude Code adapter when a Claude Code channel is saved for that Mac and user, read from the model's injected defaults; adopting a protocol agent clears the saved Claude Code channel and `remove()` clears it too, so the transport and the settings sheet always match the saved kind (`usesClaudeCode`); the setup card has "Use Claude Code" next to "Add an agent", and the settings button opens the Claude Code settings when that is the saved kind; a running turn found on connect is followed; the setup line now reads "No agent is connected. Chat talks with an agent on one of your Macs: your own agent or Claude Code. Each agent says where your data goes before Chat turns on."
- `KessikTests/ClaudeCodeAdapterTests.swift`: 24 tests with a fake SSH layer and synthetic outputs in the shape of Claude Code 2.1.341. The check passes on a version; data leaves the Mac, so the gate needs a confirmation; five check failures are one calm line; the first message captures the session id and saves it; the second message resumes it; a saved session resumes after a relaunch; New chat starts a new session; a refused permission shows as text with no choices; six malformed outputs fail calmly and end the turn; five run failures pick Kessik's lines and never show Claude Code's text; a message while a run works is refused as busy; activity labels come from the fixed set; the default is read only, every run has `--setting-sources user`, `--strict-mcp-config` and `--restricted`, and no mode skips checks; a mode change applies to the next message; six hostile messages, a long message with control and bidi characters, and a hostile folder: the command holds only the base64 of the text, which decodes back exactly, and the arguments read back the way `sh` reads quotes; a session id that is not a UUID is dropped; the mapping is saved on the phone; the run folder is removed only by a later command; a running turn is followed by the next adapter and blocks a second run; the Mac's busy answer refuses a second run on the same session; the chat model follows a running turn when it comes back; the agent kind follows the saved settings (transport, adopt, remove).

**Real check, 2026-12-10, on this Mac, scratch folder.** The exact commands the adapter builds (written out by a temporary test that was not committed) were run with zsh against Claude Code 2.1.341. First round, read only: the check printed the version marker; start printed the started marker and returned at once; the poll showed the activity `Read`, then the done marker, a sign-in count of 0 and the result line with the session id. Asked to read a file and then create one, it read the file and created nothing in the folder; plan mode wrote its own plan file under `~/.claude/plans`. `--resume` with the first session id continued the session; a made-up id gave `resume_target_not_found`. Audit round: with a project `.claude/settings.json` that allowed Bash, Edit and Write and had a SessionStart hook, the edits mode with the new flags ran no project hook and no Bash command and did write the file it was asked for; the read only mode wrote nothing in the folder. The new start command, with a resumed session and a message that starts with `--` and holds a single quote, `$(echo no)`, backticks and a newline, started; a second start on the same session answered busy; the run answered from the resumed session; a second poll read the same result again; the next command with that run to forget removed its folder. The watchdog, run with a fake `claude` and a 2 second limit, stopped the run, wrote `timeout` and status 143.

**Audit 2 fixes.** (1) `AgentChatModel.followPolls`: a Claude Code turn is followed for its run limit and one more minute (1240 polls of 1.5 seconds), a protocol agent's turn for 10 minutes as before. (2) The pending run and its start time are saved before the start command goes out; a lost start reply leaves it pending, so the next look follows it or finds it gone; a Mac that answers and starts nothing clears it. (3) The watchdog checks every 5 seconds, ends with the run (`kill "$w"` after `wait`), and stops the run only when `ps -p "$p" -o command=` still names Claude Code. (4) `--disable-slash-commands` on every run. (5) The edits text adds: "Changed files can include scripts that run later, when you or your tools run them." (6) `base64 -d`, and `base64 -D` where `-d` is not known. (7) Without `getconf DARWIN_USER_TEMP_DIR` nothing starts and the poll finds nothing: no fallback to a shared folder. Tests: 3 more (27 in all).

**Real check, audit 2, on this Mac, scratch folder, read only mode.** The same message with and without the flags. Without them: 2 user-level SessionStart hooks ran, 59 user skills and 95 slash commands loaded, the user's own installed plugins loaded, and the Bash and Skill tools were there. With `--setting-sources user --strict-mcp-config --restricted --disable-slash-commands`: no hook ran, 0 skills and 0 slash commands loaded, the user's own installed plugins did not load (only plugins built into Claude Code were listed), no MCP server, and no Bash, WebFetch or Skill tool. The run answered normally (`is_error` false), so the sign-in still works under these flags.

**Gate.** `xcodegen generate`; `xcodebuild test -scheme Kessik`: exit 65, KessikTests executed 421 tests, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed, ClaudeCodeAdapterTests executed 27 tests with 0 failures. `xcodebuild build -scheme 'Kessik Home'`: exit 0. `scripts/check-public.sh`: exit 0, generic half only (no `Config/personal-words.txt` in the worktree).

**Still owed.**

- Screenshots at the default size and AX5 in both editions: not taken in this round. The Claude Code settings are reachable now from the public Chat setup card ("Use Claude Code"). There is no Debug fake for Claude Code; the item 75 fake agent covers the chat screen.
- Chat history after a relaunch: the adapter keeps messages in memory. After a relaunch the chat shows no earlier messages (a running turn's answer does show); the session on the Mac keeps them, and the next message resumes it. Reading the session transcript back (as `ReaderTranscript` does) is a follow-up.
- Channels: the public edition has one chat, so the adapter uses the channel id `main`. Item 63's channels can key `ClaudeCodeStore` by their own ids.
- Open findings of item 75 that bind this item too, not made worse: F3 (no dedicated agent key; this adapter logs in with the saved Mac's own login, which is the point of way (a), so it needs no agent key) and F4 (the host key fingerprint is not shown on first contact; this adapter uses the same SSH path and adds no new first contact).
- Zach checks a chat with Claude Code in a scratch folder on a saved Mac.

**For Zach.**

1. The owner's call on the default permission mode is still open. It ships read only.
2. Claude Code sends the chat and the files it reads to Anthropic. Answer 6 says the protocol carries no data off the machines by design; this agent kind says `leaves_machine: true`, and the item 75 gate asks the user to confirm.
3. `--restricted` is on in both modes, not only in the edits mode, so the read only words are exact. It also ignores the user's own Claude Code settings files for these runs.
4. Item 75: JSONSerialization can read a JSON `0` back as a Boolean false, so `{"ok": 0}` reads as a refusal there instead of a malformed reply. Harmless in that direction; this adapter reads `is_error` with JSONDecoder, which takes only true or false.

Sign-off, 2026-12-10: builder Opus 5.5, auditors Opus 5.5 (two separate worktrees), branch row-76-build, relay passes 0, fix rounds 1 (non-blocking findings fixed before the code became reachable: project settings and hooks, commands in edits mode, base64 message, followed runs, watchdog, hooks 1 to 3). Fixed after audit 2: follow to 30 minutes, pending run saved before start, watchdog sleeper and pid check, slash commands off, edits text about scripts, base64 -D fallback, no shared temp fallback. Board runner's calls: read only default (owner's call still open); --restricted in both modes, so the owner's own Claude Code settings do not load (owner's call open). Open: screenshots; chat history after a relaunch; channel ids beyond main (item 63); item 75 F3 and F4; the owner's manual check on a Mac; the personal-words file is missing so check-public runs only its generic half (all open).
