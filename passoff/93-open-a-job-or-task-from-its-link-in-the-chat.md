# 93. Open a job or task from its link in the chat with a zoom into its own thread

*Opened 2026-12-10, from section 3.3 of `docs/design/reference-observation-2026-12-10.md` (the owner's favorite behavior of the reference app).*

**Model: Default (Opus 5.5). Lane AO. Waits on 72, 86, 95, /Users/zachshort/Developer/home-server/passoff/README.md item <TBD> (job and task references on messages, and the thread verb).**

## Who you are and what to read first

You are the builder of item 93 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/reference-observation-2026-12-10.md`: section 1 (Kessik Home is chat-first, revised 2026-12-10) and the sections named in "Why this exists".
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

In the reference app a task named in a reply is a link, and a tap makes the task grow out of the link into its own chat window; closing it shrinks it back into the link, so the person keeps their place. The owner named this as their favorite behavior. In Kessik Home the agent does the work, so the thread shows the agent's activity for one job or task: what it is doing, its steps, its questions and its result. Design section 3.3.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Kessik Home is chat-first (owner's decision, revised 2026-12-10, design section 1). The thread uses the agent activity view of item 95, which carries the quiet "Open the terminal" link under the steps when the job has a session. The thread adds no other session or terminal control.
- References come from the mini as structured fields on each assistant message: the job or task id, the kind (`job` or `task`), the title, the state and the index of the paragraph that names it. The mini takes them from tool results, never from model text. The phone never parses message text for links. If a message has no references, it shows no links.
- A reference is drawn as a link row under its paragraph: a kind icon (`hammer` for a job, `checklist` for a task), the title (one line, tail truncation, two lines at accessibility sizes) and the state word ("Working", "Needs input", "Done", "Could not finish"). "Needs input" uses `Theme.warning` with an `exclamationmark.circle.fill` glyph, so color is not the only cue. The row is its own `Button` view with `RowPressStyle` (item 80), because a run of text inside a paragraph cannot be a transition source.
- The zoom, iOS 18: on the link, `.matchedTransitionSource(id: ref.id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)).background(Theme.surfaceRaised) }`; the thread opens with `.fullScreenCover(item:)`, and the cover's content carries `.navigationTransition(.zoom(sourceID: ref.id, in: ns))`. The close button and the interactive swipe down both shrink it back into the link; the system draws that, so do not animate it by hand. The namespace lives in the chat view, so the source stays on screen while the cover is open.
- iOS 17: a `.sheet` with `.presentationDetents([.large])` and no zoom.
- The thread view, from the top: a 44 pt close circle (`xmark`, `Button(role: .close)` on iOS 26); a capsule with the kind icon, the title and the state (a tap opens the task sheet of item 72 as its detail); for a task, a 44 pt finish check circle at the trailing side (a tap finishes the task with `.sensoryFeedback(.impact(weight: .light), trigger:)` and an inline Undo for 8 s). Then the agent activity of item 95 as a stream: steps, updates, questions (the question card of row 13 where it exists) and the result. At the bottom, a composer that replies into the job's own topic through the normal `send` verb.
- When the agent asks a question in a job, the thread scrolls to the question and a small capsule "New reply" with a dot in the channel color floats above the composer when the question is out of view; a tap scrolls to it.
- The same thread opens from a row in Tasks (item 66) and in Work (item 67), with the same zoom from that row. Give a `taskZoomSource(id:in:)` modifier in `TaskLink.swift`; the one-line hook in `TasksView.swift` is allowed here and named in the close-out.
- Nothing in a link, a reference or the thread can start, approve or push a job. Those stay the signed buttons of the job card and the task sheet.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/TaskLink.swift` (new)
- `Kessik/Features/Assistant/TaskThreadView.swift` (new)
- `Kessik/Features/Assistant/ChatView.swift` (the link rows under a message and the cover, nothing else)
- `Kessik/Features/Assistant/TasksView.swift` (one hook: `taskZoomSource` on a task row)
- `KessikTests/TaskLinkTests.swift` (new)
- `project.yml` (the new test file in the two test lists, nothing else)

`ChatView.swift` is named by many open rows (12, 13, 19, 34, 42, 47, 48, 64, 65, 70, 72, 73, 86, 94, 95). `TasksView.swift` is named by items 66 and 69. `project.yml` is named by rows 22, 40, 46, 65, 68, 69, 70, 72 and 94. Do not start while any of them is `IN FLIGHT`.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs of items 72, 86 and 95 and of the home-server item, and read the field names the mini sends for references and for the thread. Do not invent fields.
3. Build `TaskLink` (the row and the `taskZoomSource` modifier) and test that a message with no references draws no link.
4. Build `TaskThreadView` from the agent activity view of item 95, the capsule, the finish circle and the reply composer.
5. Wire the links and the cover into `ChatView`, with the zoom on iOS 18 and the sheet on iOS 17. Add the hook in `TasksView`.
6. Tests: a reference decodes and draws one link; an unknown kind draws nothing; a finish in the thread calls the finish verb once and Undo calls it once with `done: false`; nothing in the thread calls a card, approval or job start verb.
7. Run the app: open a link, close with the button and with a swipe down, and check that the zoom shrinks back into the same link after a scroll.

## Ask before building

Nothing. The owner asked for this behavior. If the home-server item gives no topic for a job, so the reply composer has nowhere to send, stop and say so.

## Not in scope, whoever asks

- The references and the thread verb on the mini (the home-server item).
- The task sheet's content (item 72) and the agent activity view (item 95).
- Any session or terminal control beyond item 95's quiet link.
- Links inside the public edition's chat.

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

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size), with Reduce Motion off and on, in dark and light mode, of every screen you changed, and name them in the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
