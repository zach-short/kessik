# 63. Add the drawer with project channels, the New and Edit channel sheets, and filter every tab by the channel

*Opened 2026-12-10, from design row D5 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane V. Waits on 60, 61, /Users/zachshort/Developer/home-server/passoff/README.md item 177, /Users/zachshort/Developer/home-server/passoff/README.md item 226, 12.**

## Who you are and what to read first

You are the builder of item 63 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.7 (the drawer and channels), section 5.1 (the drawer), section 9, and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Features/Assistant/AssistantView.swift`, `AssistantModels.swift` and `HandoffCardView.swift` (the `RepoLook` colors around lines 183 to 190; item 12 may have renamed the card to `JobCardView`).
4. The close-outs of items 59 (the `Drawer`), 60 (the shell and its routes), 61 and home-server item 177 (the channel verbs: names, fields, and what each returns).
5. `Kessik/Components/SheetScaffold.swift`.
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

Zach decided on 2026-12-10 that channels are a first-class part of the shell, one per project plus Everything. A channel holds a project's chat, tasks, jobs, terminal sessions on any Mac, board items and outputs. This item draws the drawer, the sheets to make and edit a channel, and the one scope that every tab filters by.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.7 is the spec. The drawer: the Kessik mark and name, then Channels: "Everything" first, one row per project channel (icon, name, and one muted line such as "1 job waits for you" or "2 sessions working"), then manual channels, then "New channel". Under a divider: Remote, Drafts, About me, Health, Archived sessions. Settings is the avatar button, not a drawer row.
- The Chat, Tasks and Work tabs and the Sessions sheet show the channel picked in the drawer, with the channel name as a small capsule under the top buttons. Everything shows all channels together, with a channel capsule on each row.
- Data comes from the home-server channel verbs (item 177): one project channel per repo in the `repos` table, made automatically; manual channels; a repo that leaves the list keeps its channel marked "Not in your project list"; a project channel can be hidden from the drawer but not deleted while its repo is in the list. Taint stays per topic and is code on the mini; Kessik shows no taint control.
- A session belongs to a channel when its path is inside the repo's folder. On the MacBook the paths can differ, so the match uses the git top-level folder name against the repo name. Not verified on the MacBook layout: check it read-only on the saved MacBook and write what you saw in the close-out.
- New channel and Edit channel are a `SheetScaffold` with Cancel at the left and Create or Save at the right. A large round icon preview in the channel's color; "Change icon" opens a grid of about 30 SF Symbols (terminal, hammer, leaf, house, car, book, cart, heart, briefcase, graduationcap, gamecontroller, camera, music.note, airplane, wrench, chart.bar, paintbrush, globe, bolt, cloud, lock, person.2, calendar, envelope, doc.text, cpu, server.rack, iphone, laptopcomputer, sparkles) and a row of 9 colors: the five repo colors `RepoLook` uses today, and `Theme.accent`, `Theme.online`, `Theme.warning` and `Theme.textSecondary`. Fields: Name; Purpose ("What should the assistant know about this channel?"); Project (optional, from the repos list) and Mac (which saved Mac, or both).
- An automatically made project channel gets the icon and color `RepoLook` already picks for its repo, an empty Purpose, and the Mac from the repo list. Zach changes any of these in Edit channel, from a long press on the drawer row.
- The Purpose is Zach's own words. It stays on the mini and goes only to the local model. The phone sends it to the mini with the channel verb and keeps no copy outside the normal app cache.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/ChannelsDrawer.swift`
- `Kessik/Features/Assistant/ChannelSheet.swift`
- `Kessik/Features/Assistant/ChannelScope.swift`
- `Kessik/Features/Assistant/AssistantView.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`

`AssistantView.swift` and `AssistantModels.swift` are also named by items 64, 65, 66, 71, 72 and lane C rows. Check them against every open row before you start.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs of items 59, 60 and 177, and the files above. Confirm the channel verbs exist and read their names and shapes; do not invent fields.
3. Define `ChannelScope` (an observable): the current channel, the list, and the "Everything" case. Persist the last choice in app settings.
4. Build `ChannelsDrawer`: fill the Channels section of the `Drawer`, with the muted line per row built from existing counts (jobs that wait, sessions working). A count that is zero or unknown leaves the line out. Long press opens Edit channel.
5. Build `ChannelSheet` for New channel and Edit channel with the icon grid, the nine colors, Name, Purpose, Project and Mac. Create and Save call the channel verbs.
6. Make `AssistantView` and the shell use `ChannelScope`: the capsule under the top buttons, the chat of that channel's conversation, and the filter for jobs. Leave a clearly named parameter that items 66 and 67 use for tasks and outputs, and the Sessions sheet (item 62) uses for sessions; add the session-to-channel match function here.
7. Add the "Not in your project list" mark, Hide from drawer, and the rule that a project channel is not deletable while its repo is listed.
8. Test: scope filtering of a fixture list, the session-to-channel match for both folder layouts, and that a channel with no repo is a manual channel. Take screenshots of the drawer, both sheets, and a project channel with its capsule, at the default size and AX5.

## Ask before building

Nothing. Zach decided channels on 2026-12-10, and answer 1 settled the shell. If the MacBook folder layout does not match by git top-level folder name, stop and say so in the hand-back.

## Not in scope, whoever asks

- The top middle channel pill and quick-reply chips (item 73).
- The channel verbs on the mini (item 177) and the channel's first message (item 184).
- Tasks, Work and Sessions content (items 66, 67, 62); this item only gives them the scope.
- Any control for taint, and any way to send the Purpose anywhere except the channel verb.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots. Zach checks the drawer and the two sheets in the simulator.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 1, 3.1 and 5. This section changes three things in this file: the nine colors, the session parts, and the sheet's behavior. Where it differs from the text above, this section wins.

Kessik Home is chat-first (owner's decision, revised 2026-12-10, design section 1): sessions stay in Home one level down, reached from a job's detail or the drawer's "Sessions" place. So in Kessik Home the drawer's muted line counts jobs and cards that wait, not sessions (drop "2 sessions working"). The session-to-channel match stays, for the Sessions place.

Channel color (the owner's answers 3 and 4 in item 81; design section 3.1). Add `Kessik/Theme/ChannelPalette.swift` (new) to this row's files. It holds:

- Nine named entries, each with a dark and a light value: Coral (`Theme.accent`, the default for Everything), Rose `#F07AA8` / `#C2417A`, Plum `#C77DDB` / `#9140A8`, Violet `#9C8CF2` / `#5B4AC4`, Blue `#6FA2FF` / `#2F64D1`, Sky `#5CC6E8` / `#1C83A6`, Teal `#4FD1B8` / `#128A74`, Moss `#A9C46A` / `#5E7A22`, Graphite `#A3A3AD` / `#5C5C66`. These replace the nine colors listed above.
- `@Entry var channelAccent: Color = Theme.accent` on `EnvironmentValues`.
- The bubble fill (dark: the color at 0.30 over `Theme.surface`; light: at 0.16 over `Theme.background`) and the send glyph color (white below a relative luminance of 0.45, else black at 0.85), as functions, with a test: 4.5 to 1 for `Theme.textPrimary` on each bubble fill and 3 to 1 for each send glyph, in both modes.
- Storage on the phone: `UserDefaults` key `channelColor.<channel id>` with the entry name; `channelColor.everything` for Everything; an unknown name falls back to Coral. A color from the channel verbs seeds a new channel only.
- A new manual channel starts with a random entry other than Coral; a project channel made by the mini gets one from a stable hash of the repo name.
- Set `.environment(\.channelAccent, color).tint(color)` at the root of `AssistantView` for the current channel.
- The channel color never tints errors, warnings, the connected state, the agent mark's states, destructive buttons or signed approval buttons.

The New and Edit channel sheets, from the reference:

- The random icon and color show at once; the Name field has focus at once (`@FocusState`, set in `.onAppear`); Create stays off until the name has one letter that is not a space.
- "Change icon" expands the icon grid and the nine swatches inline in the same sheet with `Theme.Motion.standard`. Swatches are 32 pt circles that wrap at accessibility sizes; the selected one has a 2 pt `Theme.textPrimary` ring and a check glyph. A pick gives `.sensoryFeedback(.selection, trigger:)` and recolors the large preview and the whole icon grid at once with `Theme.Motion.quick`.
- Create: the Create capsule shows a small `ProgressView` and the form dims to 0.6; on success the sheet closes and the new channel opens; on failure the form comes back with a line in `Theme.danger` ("Could not make the channel.") and "Try again". Nothing fails silently.

The drawer, from the reference: an unread dot in the channel's color on rows with unread messages; the current channel's row filled with `Theme.surfaceRaised`; the tip about channels shows on the first two drawer opens and then never again (`@AppStorage("channelsTipShown")` as a count).

## Owner decision, 2026-12-10 (from the item 125 scope, owner's call 1)

The owner chose (c): channels have no chat of their own. This item changes before it is built: the drawer's channel list becomes the channel filter of the Tasks tab (item 126 groups by repo today), and "New channel" makes a group. The primary thread (items 127 and 128, home-server 218 and 219) replaces per-channel chats. The board session rewrites this prompt before the build, from `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 7 and 15.

## Owner decision, 2026-12-11 (channels the owner makes, with a repo focus)

The owner's words: "let me create the channels with more personality/icons. just everything channel by default, but allow me to have the option to prioritize/only allow work on one or more repos in a channel".

This changes the item before it is built. Where it differs from the text above, this section wins. The board session still rewrites the prompt from the design document (previous section); this section goes into that rewrite.

1. **Only Everything by default.** The drawer starts with Everything alone, then "New channel". The phone makes no channel per repo. The mini's project channels start hidden (home-server item 226), and the drawer lists only channels that are not hidden.
2. **More personality.** New channel and Edit channel keep the large preview, the icon grid and the nine colors of the reference section. Changes, decided by the coordinator on the owner's behalf (reversal: go back to the 30 symbols and no mark):
   - The icon grid grows to about 60 SF Symbols in four labelled groups (Work, Home and life, Making, Places and travel), so a channel can look like what it is for.
   - A channel can also pick one of the agent mark styles that `Kessik/Components/AgentMarkStyles.swift` already has. The drawer row and the channel capsule draw that mark in the channel color in place of the plain icon when one is picked. Everything keeps the default mark.
3. **Repo focus.** The sheet gets a "Repos" part under Purpose: a list of the repos from the repos list, each with a check, and a choice with three values:
   - "Any repo" (the default, no checks): the channel is a group and a filter only.
   - "Put these first": the checked repos come first in Tasks and Work for this channel; the other repos still show under a hairline, and work on them is allowed.
   - "Only these": Tasks and Work show only the checked repos, and the mini refuses work on any other repo while this channel is the scope. The refusal is the mini's code (home-server item 226), never the phone's.
   The choice is off until at least one repo is checked. The sheet's footer says in one line what the choice does.
4. This row now also waits on home-server item 226 (`/Users/zachshort/Developer/home-server/passoff/README.md` item 226), which stores the repo list and the focus and enforces "Only these".

## Owner decision, 2026-12-11 (a long press menu on a channel)

The owner asked for a long press menu on each channel row in the drawer. Build it with the channel model, not before it, because each item acts on a stored channel.

- Items, in this order: Instructions (the channel's standing note for the agent), Customize (symbol, color and mark, the picker this item already adds), Archive (hides the channel; its tasks stay in Everything), then a divider and Delete in the destructive style, behind a confirmation that says what goes.
- Everything has no Archive and no Delete. Its menu shows Instructions and Customize only.
- Use the system `contextMenu` with a preview of the row, as the Jobs page does since 2026-12-11.
