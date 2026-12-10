# 72. Add the task sheet for suggestions and jobs

*Opened 2026-12-10, from design row D22 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5); Deep review of Start. Lane V. Waits on 65, /Users/zachshort/Developer/home-server/passoff/README.md item 183, 12, 44, 73.**

## Who you are and what to read first

You are the builder of item 72 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.3.1 (the task sheet), section 13 (the thread title), section 6 (privacy notes), section 9, and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Features/Assistant/JobCardView.swift` (or `HandoffCardView.swift`), `ChatView.swift`, `AssistantModels.swift`, `Kessik/Components/InsetQuote.swift`, `SheetScaffold.swift`.
4. The close-outs of items 65 (the suggestion card), 183 (the detail verb), rows 12 and 44, and item 73.
5. `Kessik/Features/Terminal/ReaderTranscript.swift` (how the reader view reads a session transcript, for the task list).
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

One detail sheet for a suggestion, a task row, a job card in the chat and a row in Work. The compact card stays in the chat; the sheet holds the detail. It must show exactly what Claude gets, and the steps must stay display only: they are never sent as task text. A bug that lets a suggestion's detail reach a job passes every visual check, so Start gets a Deep review.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.3.1, from the top: 1) Title (the suggestion title or the job's task line). 2) Why: a short paragraph, what was noticed, where (a source chip), and what the job will do; for a job from Zach's own message it says "From your message at 14:02" with the repo. 3) Noticed (a suggestion) or Started (a job) with the time. 4) Suggested steps: a checklist with empty dashed circles. Before Start the steps come only from Zach-owned text (a recipe's steps, or the board item's prompt file); for a free-text job the section says "Claude writes the plan first." and fills from the job's plan once it runs (kind `plan`). While it runs, a step gets a check when the session's task list marks it done, read from the session transcript. 5) Decisions and updates: one line per event, with source and time. 6) Resources: mail thread (read-only sheet from the mini), board item, file, repo and branch, PR. A mail resource is never sent anywhere. 7) Bottom bar: a round trash button and a full-width Start task button (the one filled button). A running job: Reply, Stop and Open session. A finished job: Review, Push and Undo (row 44).
- Start task is Zach's tap that starts the job. The tap is always needed. Use the existing approval path of the job card, with the effective level from the bridge, and the key rule of item 56. Do not write level numbers into this sheet. The sheet shows the exact task text Claude gets under "Claude gets exactly this" (`InsetQuote`), as the card does today.
- The steps are display only. They are never part of the task text and never go into `send`, a job start or a card verb. A test proves it.
- Trash dismisses the suggestion and teaches the suggester: a sheet asks "Why hide this?" with three choices (Not useful, Not now, Wrong project) and an optional note (`HideReasonSheet`). The record keeps the source kind and the choice; the note stays on the mini. On a job card, trash is Reject (`card-reject`).
- Section 13, the thread title: when a reply starts work, a small line with a chat icon names the task, and later updates attach to it. Use the job or task title from the handoff card. It is a small component in `TaskSheet.swift`, used by `ChatView.swift`.
- Not verified (section 9): that the session transcript holds a task list that the sheet can check off. Check it on a real transcript; if it does not, show the steps without checks and say so in the close-out.
- For a mail-based suggestion the Why text comes from the local model on the mini and shows on the phone only. Never copy it into any send, job, card or log.
- `ChatView.swift` is added to this item's files for the thread title line only. `project.yml` is here for the new test file in the two test lists. `project.yml` is shared with rows 22, 40, 46 and items 59 to 76 that name it; they never run at the same time.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/TaskSheet.swift`
- `Kessik/Features/Assistant/HideReasonSheet.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`
- `KessikTests/TaskSheetTests.swift`
- `Kessik/Features/Assistant/ChatView.swift`
- `project.yml`

`ChatView.swift` and `project.yml` are not in the design's list for this row. They are here for the edits named in "What is fixed". Lane order in lane V is 63, 73, 72: this item waits on item 73 for that reason (the design does not list it).

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5); Deep review of Start). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the files and close-outs above. Read the detail verb of item 183: its fields, and which of them are tainted.
3. Add the detail model and the calls (detail, hide with reason) in `AssistantModels.swift`.
4. Build `TaskSheet` with the seven parts, the compact open from a suggestion card, a task row, a job card and a Work row, and the bottom bar states (before Start, running, finished).
5. Build `HideReasonSheet` with the three choices and the optional note. Wire trash: a suggestion goes through the hide-with-reason call; a job card goes to Reject.
6. Build the thread title line and use it in `ChatView.swift` where a reply starts work.
7. Wire Start task to the card's existing approval path, and show "Claude gets exactly this" with the task text the server returns. Make the steps a separate display-only view with no call that takes them as input.
8. Add `TaskSheetTests` (and put the file in the two lists in `project.yml`): Start shows the exact task text; the steps are never part of any outgoing call; a mail suggestion's sheet offers no card or reference action; trash on a job is Reject.
9. Ask for the independent Deep (Fable 5.2) review of the Start path and the display-only rule, read only, in its own worktree. Fix its findings or record why one stands. Take screenshots at the default size and AX5.

## Ask before building

Nothing. The detail shape is fixed by the design and by item 183.

## Not in scope, whoever asks

- The detail verb (item 183) and the suggestion verb (item 176).
- The diff sheet and Push, Ask for changes and Undo logic (row 44); this item only shows their buttons for a finished job.
- Level numbers or key choices: they stay where row 56 and the bridge put them.
- Any use of the steps, the Why text or a mail resource as task text.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; a test that Start shows the exact task text and that steps are never part of it. Add the Deep review's result to the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 1, 3.3 and 5.

- Kessik Home is chat-first (owner's decision, revised 2026-12-10, design section 1). For a running job the bottom bar is Reply and Stop. "Open session" leaves the bar and becomes a quiet text link "Open the terminal" (`.appFootnote`, `Theme.textSecondary`, `terminal` glyph) under the steps, shown only when the job has a session. The sheet's middle sections use the agent activity view of item 95 for steps and updates; if item 95 has not landed, build the sections as written above with the link under the steps.
- The sheet is also the detail of the thread of item 93: a tap on the thread's capsule opens it.
- "Needs input": when the agent asks a question, the sheet shows the question first, above Why, with `exclamationmark.circle.fill` in `Theme.warning`, and the state line turns amber. `.sensoryFeedback(.warning, trigger:)` fires once if the state changes while the sheet is open.
- Under Decisions and updates, "Updated <time>" (`.contentTransition(.numericText())`) and pull to refresh.
