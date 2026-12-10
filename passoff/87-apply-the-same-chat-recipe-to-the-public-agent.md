# 87. Apply the same chat recipe to the public agent chat

*Opened 2026-12-10, from proposed row P8 of `docs/design/polish-audit-2026-12-10.md` (findings F1, F2, M4, L10, C10).*

**Model: Mechanical (Sonnet 5.5). Lane AI. Waits on 86, 80.**

## Who you are and what to read first

You are the builder of item 87 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/polish-audit-2026-12-10.md`: the section "How this was checked" and the findings named above.
3. The files in "Files it owns" below, and the close-outs of the items in "Waits on".
4. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask the owner first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command the owner runs; print it.
- The `agent` user never gets access to the owner's home folder or the owner's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

The public edition chat has the same waiting problems as the Home chat. This row copies the recipe of item 86 to it. Item 86 must be committed first, because the recipe is read from its result.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. **Item 76 adds three hooks to `Kessik/Features/Agent/AgentChatView.swift`.** Read the file after item 76 lands and keep its hooks working; do not move or rename them.

Apply the recipe of item 86 to `Features/Agent/AgentChatView.swift`:

- **F1, optimistic send (`AgentChatView.swift:160-178`).** Append a local pending message at once, replace it when the server returns the real one, mark "Not sent. Tap to try again" on failure and keep the text. Pending at `.opacity(0.7)`; `.sensoryFeedback(.error, trigger: failedID)`.
- **F2, faster reveal (`AgentChatView.swift:223-235`).** Poll at 400 ms for the first 5 s, then 1 s, then 1.5 s. Reveal with the same text fade as item 86.
- **M4, transitions (`AgentChatView.swift:328-331`, scroll at `:337`).** Rows rise and fade in; the list stays pinned with `.defaultScrollAnchor(.bottom)` and `.scrollPosition(id:anchor:)`. Remove the manual scroll with the default curve. The typing row at `:451-467` uses the same wave as item 86.
- **L10, bubble shape (`AgentChatView.swift:429-446`, radii at `:437` and `:499`).** Maximum width 78 percent, `UnevenRoundedRectangle` tail corner, `.lineSpacing(4)` for assistant text, radii from `Theme.Radius`. **The bubble color stops until item 81 is answered** (the audit recommends neutral `Theme.surfaceRaised`).
- **C10, copy (`AgentChatView.swift:152`).** "The agent is still answering. Your message is kept; send it when the answer is in." becomes "Still answering. Your message is saved." Better: queue the message and send it when the turn ends, so the person does nothing. If you queue, a queued message is sent once, in order, and a cancelled turn does not send it.
- The error state: `AgentChatView.swift:231` and `:413` (empty text) follow the item 86 pattern for errors and empty states.

This edition has no job cards; nothing here may name a Home-only type. The public build must stay clean: `scripts/check-public.sh`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Agent/AgentChatView.swift`
- `KessikTests/AgentChatSendTests.swift` (new)

`AgentChatView.swift` was owned by row 75 (`DONE`) and is changed by item 76 (`IN FLIGHT`, three hooks; its row lists other files, so the clash is not on the board: check with its builder before you start). No other open row names it. Do not start until item 76 is `COMMITTED` and item 86 is `COMMITTED`.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm items 76 and 86 are `COMMITTED`; if not, stop.
2. Read the close-out of item 86 and `AgentChatView.swift`, and find the three hooks of item 76.
3. Apply F1, F2, M4 and L10 (shape only) as in item 86, with the same test shapes.
4. Change the copy (C10).
5. Build the public edition and run its test target. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

The bubble color waits on item 81.

## Not in scope, whoever asks

- The Home chat (item 86).
- The agent protocol and client (items 74, 75, 76).
- Server streaming.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild build -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```

Green means: the test run exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, the Home build exits 0, and `check-public.sh` is clean. One xcodebuild at a time on this Mac: wait with `until ! pgrep -x xcodebuild >/dev/null; do sleep 20; done`.

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 3.1, 3.2 and 3.5. Copy item 86's additions of 2026-12-10 to the public agent chat: the reply that grows out of the thinking bubble with the same `TextRenderer` reveal and the same Reduce Motion rule, the times on a sideways swipe, the jump to bottom button and the "New" divider. The owner's bubble takes the channel color from item 63's `ChannelPalette.swift` (`Kessik/Theme/`, so it builds in the public edition); the public edition's channel is the Claude Code session channel of item 76, keyed `channelColor.<channel id>` the same way. Nothing here may name a Home-only type.
