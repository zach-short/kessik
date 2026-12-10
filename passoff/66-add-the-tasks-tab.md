# 66. Add the Tasks tab

*Opened 2026-12-10, from design row D8 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane W. Waits on 60, 65, /Users/zachshort/Developer/home-server/passoff/README.md item 178.**

## Who you are and what to read first

You are the builder of item 66 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.4 (Tasks), section 5.3 (the suggestion list), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. The close-outs of items 60, 65 and 178 (the tasks verbs), and `Kessik/Features/Assistant/AssistantModels.swift`.
4. `Kessik/Components/CalmCard.swift`, `ListRow.swift`, `SectionLabel.swift`, `SkeletonRows.swift`, `CalmState.swift`.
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

Tasks: Zach's own tasks, suggestions next to them, and his real board rows read-only beside them. A task is his own item in a list on the mini (answer 2). Board rows stay in the repositories; they show here read only, with a Start that makes a reference card.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.4: a large title "Tasks", a Today and All segment, and a search button. Sections: Your tasks (a check circle, the title, a muted line with the repo or due day; swipe to finish or delete); Suggested (the suggestion list of item 65, each row with a lightbulb icon); Boards (open board rows, read only, grouped by board, each with Start, a reference card).
- At the bottom, above the tab bar, a pill field "Add a task..." with a place for a mic. Item 69 puts dictation in that place. A task that names a repo gets a "Start as a job" action, which opens a clean chat topic with the task text as Zach's own message; the text is his, so the clean-room writer may use it.
- Above Suggested, a row of small round source icons (mail, calendar, boards, repos) shows what the suggestions read. A tap opens "What the assistant can do" through the `ShellRoute` that item 60 made; item 71 gives it the page.
- Answer 2: a task is Zach's own item in a task list on the mini; board rows show beside it, read only; suggestions refresh when the app opens and at the digest time. A task is not a board row and never goes into a repository.
- The tab follows the channel scope of item 63: a project channel shows its repo's tasks and boards, Everything shows all with a channel capsule on each row.
- No fake data and no empty-state jokes. States: loading (skeleton), empty (a short calm line), offline (the shared connection state).
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/TasksView.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`

Item 69 adds a dictation button to the task field in `TasksView.swift` after this item. Leave the field's trailing slot as a closure parameter.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs and confirm the tasks verbs (item 178), the board list verb (row 132) and the suggestion list (item 176) shapes.
3. Add the task model and the calls (list, add, finish, delete) in `AssistantModels.swift`.
4. Build `TasksView`: the title, the Today and All segment, search, the three sections with the row styles above, swipe actions, and the "Add a task..." field with a trailing slot.
5. Wire Start on a board row to the reference card route of row 34, and "Start as a job" to a clean topic that carries the task text as Zach's own message.
6. Host the view in the Tasks tab slot that item 60 made (replace its placeholder).
7. Take screenshots of Today, All, empty and offline, at the default size and AX5.

## Ask before building

Nothing. Answer 2 settled what a task is and how often suggestions refresh.

## Not in scope, whoever asks

- The tasks verbs (item 178), the suggestion verb (item 176), the capabilities page (item 71), dictation (item 69).
- Making a task a board row.
- Any push notification for tasks or suggestions.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots of Today, All, empty and offline.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 4 and 5. Kessik Home is chat-first (design section 1): the agent does the work, and the Tasks tab shows its state.

- A note or a hand-off (the owner's "do better" item). Return in "Add a task..." adds a note: a task on the mini, with no work started. Starting work is a separate action: a "Hand off" item in the row's long-press menu and a leading swipe, which opens a clean chat topic with the task text as the owner's own message (the "Start as a job" of the text above, renamed). A title of one or two words never starts work on its own.
- Optimistic add: the row appears at the top at once with `Theme.Motion.settle`; if the add verb fails, the row stays with "Not added. Tap to try again." in `Theme.danger` and `.sensoryFeedback(.error, trigger:)`.
- A handed-off task shows the agent's state on its row: a small spinner ring in place of the check circle and "Working" with "Just started" while it runs; `exclamationmark.circle.fill` in `Theme.warning` and "Needs input" when the agent asks; a tap opens the task sheet (item 72), or the thread of item 93 once it lands.
- A visible finish (the owner's "do better" item): the check circle on every open row is the finish target (44 by 44 pt hit area), and a leading swipe "Done" with `allowsFullSwipe: true`. The first two times the list shows, one line under the first row says "Tap the circle to finish a task." (`@AppStorage` count).
- Delete: a trailing swipe; the row dims to 0.4 in place with an outlined "Undo" capsule for 8 s or until the next action, then the delete verb runs. No confirm dialog. Finish also has an inline Undo for 8 s (task-finish with `done: false`).
- Swipe actions on an open task: trailing "Delete" (destructive) and "Rename", and "Move" (to another channel, `arrow.turn.up.right`) when channels exist. A finished task: "Rename" and "Delete" only.
- Rename: an alert with a text field and the line "A task title can be up to 200 characters." (the cap of home-server item 178); the row updates at once.
- Long press on a row: `.contextMenu` with Not done (finished rows), Hand off (open rows), Rename, Move, Delete.
- Finished tasks sit in a collapsed group "Done, N" (a `DisclosureGroup`), open in place.
- Loading: `SkeletonRows(count: 5)`. Empty in a channel: `ContentUnavailableView` with the line "Nothing here yet." and an action "Suggest tasks", which asks the suggestion verb for this channel. Nothing today: a `checkmark.circle` in `Theme.online`, "All quiet", "Nothing for today."
- Item 178's close-out says finished tasks count toward the 1000 cap: the collapsed group gets "Clear finished" (with an inline Undo).
