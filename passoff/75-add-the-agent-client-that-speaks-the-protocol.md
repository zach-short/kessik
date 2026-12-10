# 75. Add the agent client that speaks the protocol, behind a capability check, in the public edition

*Opened 2026-12-10, from design row P2 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane Z. Waits on 74, 60.**

## Who you are and what to read first

You are the builder of item 75 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, the "Answers" section (answer 6), section 5.1 (public edition shell), section 5.2 and 5.3.0 (what a chat shows), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `docs/agent-protocol.md` (item 74) in full, and its close-out.
4. `Kessik/App/Shell.swift` (item 60), `Kessik/Features/Assistant/ChatView.swift` and `AssistantLink.swift` (what the Home chat does), `Kessik/Components/ChatBubble.swift`, `Composer.swift`, `ReplyChips.swift`, `PillComposer.swift`.
5. `project.yml` (the public `Kessik` target excludes `Features/Assistant`) and `scripts/check-public.sh`.
6. `Kessik/SSH/` and `Kessik/Models/Models.swift` (how Kessik opens an SSH connection to a saved Mac).
7. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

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

The public edition should have Chat too, with the user's own agent behind it. This item adds the client side of the open protocol: it connects to the user's agent over SSH, asks what the agent can do, and enables Chat only when the agent passes the capability check. A fresh install of the public app looks exactly as it does today until an agent is added.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Answer 6 (new owner's call 6, 15:09 EST): the public edition gets Chat too, with two ways to plug in an agent: (a) Claude Code on the user's own Mac, in their repos, over SSH, with no server to install; and (b) a small open agent protocol, published with Kessik, so a user can connect their own home agent the way Kessik Home connects to the mini. This replaces option (a) of section 5.5 ("public edition has no Chat"). The protocol carries no data off the user's machines by design.
- The public build excludes `Features/Assistant`, which holds Home-only job, bridge and home-agent code. Do not include that folder in the public target. Build the public chat in a new folder `Kessik/Features/Agent/` from the shared components (`ChatBubble`, `Composer` or `PillComposer`, `ReplyChips`), which compile in both editions.
- Capability check: on connect, the client sends the `hello` request of the protocol and enables Chat only when the reply names a protocol version the client knows, includes the required chat verbs, and carries the data statement. A failed check leaves Chat off and shows one calm line that says why (for example "This agent speaks a newer protocol."). Show the data statement to the user on the agent's settings page before the first chat.
- The client holds no model, no mail and no calendar. It sends the user's text and shows replies. It never sends anything to a third party. Quick-reply choices are display and a tap sends text only. A chip never approves. A model never approves a permission prompt.
- Approvals: the public client supports the protocol's signed approvals only if the agent offers the optional jobs group. For this item the client shows a card the agent sends as read-only text with no action button, unless item 76 or a later row adds approvals. Do not add a path that approves anything.
- The public repository holds no personal data. Test fixtures are synthetic. `scripts/check-public.sh` must pass.
- Where Chat shows (a tab in the shell, or a screen from the drawer) depends on Zach's answer to the question under item 60, "Ask before building". Read item 60's close-out. If Zach has not answered, build the Chat screen so that both placements work, ship the drawer placement, and say so in the close-out.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Agent/AgentClient.swift`
- `Kessik/Features/Agent/AgentCapability.swift`
- `Kessik/Features/Agent/AgentChatView.swift`
- `Kessik/Features/Agent/AgentSettingsView.swift`
- `KessikTests/AgentClientTests.swift`

These are new files (the design names no paths for this row, so the names are the item's choice). The shell edit that shows the Chat entry is one line in `Kessik/App/Shell.swift` (item 60's file) through its `ShellRoute`; if that needs more than a route, stop and say so in the hand-back. `AgentClientTests.swift` is a shared test (it compiles in the public test bundle), so it needs no `project.yml` change.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read `docs/agent-protocol.md` and its close-out first. Everything you build follows it, and a disagreement goes in the hand-back, not into the code.
3. Build `AgentCapability.swift`: the `hello` reply model, the version check, the required verbs check, the data statement, and a result type with a calm reason for each failure.
4. Build `AgentClient.swift`: connect to an agent over the existing SSH layer, send one request per connection in the protocol's shape, parse the reply with size caps, and expose `send`, `conversation` and `turn` calls. Treat every reply as hostile text: validate the fields, never run or open anything from it.
5. Build `AgentSettingsView.swift`: add an agent (pick a saved Mac, enter the entry point name the protocol uses), run the capability check, show the data statement and the result, and remove the agent.
6. Build `AgentChatView.swift`: the messages, the pill composer (no mic and no voice button), quick-reply chips from the reply, the activity pill from the protocol's label set, and the calm offline state. No approvals.
7. Show the Chat entry only when an agent is connected and has passed the check, through `ShellRoute` in `Shell.swift`.
8. Test with a fake agent that returns fixtures: a good `hello`, a newer version, a missing required verb, a malformed reply, an oversize reply, and a reply with a card (shown read only). Chat stays off for every bad case. Run `scripts/check-public.sh` and the Kessik gate. Take screenshots of both editions at the default size and AX5: a fresh public install (unchanged), the settings page, and a chat with a fake agent.

## Ask before building

**Owner's call:** Does the public Chat show as a tab in the pill bar (Chat, Sessions, Remote), or only from the drawer? This is the same question as under item 60, and Zach's answer there decides it. Recommendation: a tab, shown only while an agent is connected and passes its check. Either answer may be no.

## Not in scope, whoever asks

- The protocol document (item 74) and any change to it.
- The Claude Code chat adapter (item 76).
- Any home-server specific code, host, key or verb.
- Approvals, jobs and signed taps in the public client.
- A hosted service or an account.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. Also run `scripts/check-public.sh` and make sure it passes, and make sure both the Kessik and KessikHome schemes build. Zach checks a fresh public install (no change) and the add-an-agent flow with the fake agent.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

**Done when:** the public edition has an agent client that runs the capability check of `docs/agent-protocol.md` and turns Chat on only when every check passes, with tests against a fake agent. **Model:** Default (Opus 5.5). **Branch:** row-75-build.

**What changed and why.** New folder `Kessik/Features/Agent/`, compiled into both editions (it is under `Kessik/` and not excluded).

- `AgentCapability.swift`: `AgentWire` holds every protocol constant in one place (wire value `kessik-agent`, known versions, chat verbs, size caps, choice caps, text lengths, activity labels, error codes), each marked as pending ratification by Zach. The `hello` and `health` models, the check (steps 2 to 7 of "What a client must check before it enables Chat") with a calm reason for each failure, `AgentConfig` (what the user agreed to, in UserDefaults), and `AgentGate`, which turns Chat on only when the check passed, the user saw the current data note, and, when data leaves the machine, the user confirmed it.
- `AgentClient.swift`: the request line builder (chat verbs only, and only verbs the agent lists; numbers 1 to 9 digits; base64url payload; the grammar regex; the request cap), the reply parser (refuses over the reply cap, reads the last line that starts with `{`, needs `ok` to be the JSON value true, shows its own words for a refusal and never the agent's error text), `send`, `conversation`, `turn`, `conversations` and `health`. `send` refuses until the check passed. Turns with more than 4 choices, a choice over 30 characters or a choice with a line break are refused whole. The SSH transport uses the existing login path (`SSHClient.connect`, which checks the host key, check 1) and Citadel's `maxResponseSize`, so an oversize reply stops at the cap and is refused. A Debug-only fake agent (`-KessikFakeAgent` launch argument) answers from synthetic fixtures for screenshots and Zach's manual check.
- `AgentSettingsView.swift`: pick a saved Mac, enter the agent user (empty means `agent`), run the check, show the result and the data statement, confirm when data leaves the Mac, turn on Chat, check again, remove the agent. A changed data note turns Chat off until the user sees it here again.
- `AgentChatView.swift`: the setup card (same words as the item 60 card) while no agent passes, then the chat: verbatim text bubbles (no markdown, no links), a read-only card with no button, the activity pill from the label set, quick-reply chips that send their text through `send`, the pill composer with no mic and no voice, one calm line when a send fails, and Try again (never an automatic retry).
- `KessikTests/AgentClientTests.swift`: 29 tests with a fake transport. Good hello; newer version; missing verb; missing chat group; wrong protocol name; malformed replies (not JSON, an array, `ok` as 1, a version as text, empty, a refusal); oversize hello and oversize chat reply refused; no data statement; too small reply limit; long name; down and degraded health; offline; data that leaves the machine needs confirmation; changed data note; no chat text before the check passes; the send line fits the grammar and carries only conv and text; only chat verbs can be built; a refusal is not retried and its text is not shown; a card is read as title and detail only; a chip saying "Approve" goes out as an ordinary send; the chat model stays off for a newer agent.

**Placement.** Item 60 made Chat a public tab. Shell.swift is owned by item 71 now, so this item did not edit it. The line it needs, in `Shell.page(_:)` under `#else`:

    case .chat: AgentChatView()

in place of `case .chat: ChatSetupCard()`. After that, `ChatSetupCard` in Shell.swift is unused and can go. No `ShellRoute` change is needed: `AgentChatView` shows the setup card itself until an agent passes.

**Gate.** `xcodegen generate`; `xcodebuild test -scheme Kessik`: exit 65, 371 tests, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed, AgentClientTests 29 passed. `xcodebuild build -scheme 'Kessik Home'`: exit 0. `scripts/check-public.sh`: exit 0, generic half only (no `Config/personal-words.txt` exists in the worktree or the main checkout).

**Still owed.**

- Apply the Shell.swift line above after item 71 lands.
- Screenshots at the default size and AX5 (fresh public install, the settings page, a chat with the fake agent). Not taken: the chat is not reachable in the app until the Shell.swift line is applied. Launch with `-KessikFakeAgent` in Debug and pick "Test Mac".
- The brief names `ChatBubble`, `Composer` and `ReplyChips` components. They do not exist under `Kessik/Components` (the Home bubble and chip are in `Features/Assistant`, which the public build excludes). This item drew its own bubble, chips and card inside `Features/Agent` and used the shared `PillComposer`.
- The dedicated per-device agent key of the protocol is not made here. The client logs in through the existing SSH login path for that user (as Kessik Home does for its agent user).
- The `ping` only fallback of the protocol is not implemented: an agent without `hello` fails the check.

**For Zach.** (1) Ratify the constants in `AgentWire` (item 74 open). (2) Protocol version 1 defines no card in a chat message. The client reads an optional `card` object (`title`, `detail`) on a message as text only, to meet this brief's card fixture. Either add it to the protocol or drop it.

Sign-off, 2026-12-10: builder Opus 5.5, auditor Opus 5.5 (separate worktree), branch row-75-build, relay passes 0, fix rounds 0. Fixed after the audit: checks run again on reconnect (F1), stderr cap (F2), card decode dropped until the protocol defines it (F5), settings save the checked values (F6), connections and the send loop closed (F7), no lost message during a turn (F8), 44 pt targets and wrapping chips (F9), data-statement reason and bidi characters (F10). Open: F3 a dedicated agent key, F4 the host key fingerprint shown on first contact, both required by the protocol before the public Chat ships; machine_id before any approvals row; protocol constants wait for ratification; screenshots at the default size and AX5 (all open).
