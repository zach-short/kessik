# 73. Add quick-reply chips under assistant messages and the channel pill

*Opened 2026-12-10, from design row D25 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane V. Waits on 63, /Users/zachshort/Developer/home-server/passoff/README.md item 184, 19.**

## Who you are and what to read first

You are the builder of item 73 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.3.0 (quick-reply chips), section 5.1 (the channel pill), section 5.7 (the first message in a channel), section 13 (activity chips, Seen, numbered choices), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. The close-outs of row 19 (it adds `ReplyChips`), item 63 (`ChannelScope`) and item 184 (choices, activity labels, the first message, Seen).
4. `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Components/ChatBubble.swift`, `EventPill.swift`, and `Kessik/App/Shell.swift`.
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

Chips are the quick way to answer the assistant: capsules under a message, each with a reply arrow. A tap sends that exact text as Zach's own message. The same item draws the channel pill at the top of the shell, the activity pill under a working assistant message, and the Seen mark under Zach's last message. A chip must never look like, or act as, an approval.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.3.0: when the assistant offers choices, the message carries a short list (at most four, each at most 30 characters). Kessik draws them as capsule chips under the bubble, each with a reply arrow (`ReplyChips`, which row 19 adds; this item extends it). A tap sends that exact text through the normal `send` verb, and the chips go away. The composer stays open, so Zach can always type something else.
- A chip never approves anything. A job start, a permission answer, a send or any other action with a level stays a signed card with its own buttons. The server drops a choice that names a card action word (Approve, Allow, Send, Push, Delete); the phone also drops one, and tests that. In a tainted topic, choices are allowed, because a tap only sends text in that same tainted topic.
- Section 5.1, the channel pill: in any channel except Everything, the top middle button is a pill with the channel's icon and name, with a thin ring in the shared connection state tint. A tap opens a short menu: switch channel (the drawer list as a sheet), Edit channel, and What the assistant can do. In Everything the middle button stays the status button.
- Section 13, activity chips: while the assistant works, one pill under its message names the step in plain words. The label is fixed text per tool from the server (item 184): search_mail is "Searching your mail", list_events is "Checking your calendar", remember is "Saving to memory", jobs_status is "Checking jobs", plus thinking, working on tasks and searching files. Never show model text there.
- Section 13, Seen: Zach's last message shows "Seen" once the mini has stored the turn (the field comes from item 184).
- Section 13, numbered choices answered in text: the chips cover this. A typed answer still works.
- The first message of a new channel (section 5.7) is built by code on the mini (item 184) and arrives with its chips. This item only draws them.
- `Shell.swift` is added to this item's files for one edit: the channel pill in the top middle slot. Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/ReplyChips.swift`
- `Kessik/Features/Assistant/ChatView.swift`
- `Kessik/Features/Assistant/ChannelPill.swift`
- `Kessik/App/Shell.swift`

`Shell.swift` is not in the design's list for this row. It is also named by items 60 and 71. `ChatView.swift` is also in lane C and items 64, 65, 66, 70 and 72.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs and confirm the field names for choices, the activity label and Seen on the `conv` and `turn` replies (item 184).
3. Extend `ReplyChips`: the reply arrow, the capsule style from `Theme`, the four and 30 character limits, and a drop rule for a card action word (case-insensitive, whole word).
4. In `ChatView.swift`, draw the chips under the latest assistant message that has choices, send the exact text on a tap, then clear the chips. Draw the activity pill under a message that is still working, and "Seen" under the last message of Zach's that the mini stored.
5. Build `ChannelPill` with the ring tint and the short menu, and put it in the top middle slot of `Shell.swift` for every channel except Everything.
6. Test: a chip tap sends exactly its text through `send` and calls nothing else; a choice with an action word is dropped; more than four choices show four; a tainted topic still shows chips. Take screenshots of chips, the activity pill, Seen and the channel pill, at the default size and AX5.

## Ask before building

Nothing.

## Not in scope, whoever asks

- The server half: choices, labels, Seen and the first message (item 184).
- The drawer and channel sheets (item 63).
- Any chip that performs an action other than sending its own text.
- Voice (item 70): a spoken answer never taps a chip.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; a test that a chip tap only sends text.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 3.1, 4 and 5.

- The work comes in four stages under the owner's sent message: a single small dot in the channel color until the first label arrives; then the activity pill with an icon per label id (thinking `ellipsis`, mail `envelope`, calendar `calendar`, memory `brain`, files `doc.text.magnifyingglass`, jobs `hammer`, working `gearshape`), with `.contentTransition(.symbolEffect(.replace))` and the label text crossfading on a change; then the typing wave of item 86 once the label clears; then the reply.
- A slow step says why (the owner's "do better" item): when one label has shown for more than 10 s, a second line under the pill says "The first look at a new source takes longer." for mail, calendar and files, and "Still working." otherwise. Fixed text on the phone; no model text.
- History cleans itself: chips under any message older than the newest assistant message fade out with `Theme.Motion.fade`, whether or not one was used.
- The channel pill shows the channel's name as the owner typed it, truncated at the tail, never a slug; its icon takes the channel color.
- **Owner's call C** (design section 7): a tap on the channel pill opens a channel home sheet instead of the short menu: the large icon in the channel color, the name, the Purpose, Edit channel, and "Start here" rows ("Hand off a task", "Ask about this project") that only change the composer's placeholder and focus it (item 83's focus hook). The recommendation is yes. If it is not answered, build the short menu as written above.
