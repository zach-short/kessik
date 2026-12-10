# 64. Add the home screen: greeting, brief, profile with source chips

*Opened 2026-12-10, from design row D6 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane W. Waits on 60, /Users/zachshort/Developer/home-server/passoff/README.md item 175, 19, 42.**

## Who you are and what to read first

You are the builder of item 64 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.2 (the home screen), section 6 (privacy notes), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Features/Assistant/ChatView.swift` and `AssistantModels.swift`; `Kessik/Features/Assistant/FactsView.swift` (About me, where a fact opens).
4. The close-outs of items 60, 175 (the profile and brief verbs), 19 (the calm chat) and 42 (the brief line).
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

The Chat tab should open like a good assistant: a greeting, a short brief of what happened, and a short profile of how Zach works with chips that open the sources. The local model on the mini writes the profile and the brief; they never leave the phone and the mini. This is the part that makes the assistant feel fitted to him.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.2, from the top: 1) a greeting line with the date; 2) the brief, one card with a short paragraph (jobs that ended, drafts that wait, the shadow match rate), from items 141 and 42 and the verb of item 175; 3) the profile, on first open and then once a week, a short paragraph about how Zach works, with source chips; 4) up to three suggestion cards (item 65 fills this slot); 5) the chat with day separators, topic dividers and job cards in place.
- A chip is a small capsule with an icon for its kind (fact, mail, board row, job, repo) and a short label. A tap opens the source: a fact opens About me, a board row opens its row, a job opens its card, a mail thread opens a read-only sheet from the mini. A long press offers "This is wrong", which opens a fact edit (the correction is a fact).
- The profile is shown on the home screen with a weekly refresh and a Hide on the card (design 5.2, option (a), the recommendation and the design).
- The text of the brief and the profile comes from the mini and is shown only on the phone. It never goes into a job, a clean-room call, Telegram or any log. Chips come from structured source references that the verb returns, not from parsing model text.
- A mail thread sheet is read-only and comes from the mini. If no existing verb reads one thread for display, do not invent a verb and do not fake the sheet: show the mail chip with its label and no tap target, and record the need in the close-out as a home-server row to add.
- Source chips are a shared component (`SourceChip`); item 65 and item 72 reuse it. Keep it small and free of this screen's logic.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/HomeHeader.swift`
- `Kessik/Features/Assistant/SourceChip.swift`
- `Kessik/Features/Assistant/ChatView.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`

`ChatView.swift` and `AssistantModels.swift` are also in lane C (rows 12, 13, 18, 19, 34, 42, 47, 48) and in items 63, 65, 66, 71, 72, 73. This item runs after rows 19 and 42 and never at the same time as the others.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the files above and the close-outs. Confirm the shape of the profile and brief verbs (item 175).
3. Add the model types for the profile, the brief and a source reference, and the calls, in `AssistantModels.swift`. Show a calm skeleton while loading and a calm state when the mini does not answer; never show an error code.
4. Build `SourceChip` and the open-the-source routes (fact, board row, job, repo; mail only if a read verb exists, per "What is fixed"). Add the long press "This is wrong" that opens the fact edit prefilled with nothing from the profile text.
5. Build `HomeHeader` with the greeting line, the brief card and the profile card (Hide, weekly refresh). Put it at the top of the chat scroll in `ChatView.swift`, above the suggestions slot and the chat.
6. Add tests: a chip of each kind routes to its source, a hidden profile stays hidden until the weekly refresh, and no profile text is passed to any send, job or card call. Take screenshots at the default size and AX5.

## Ask before building

Nothing. The design's recommendation (option (a)) is the design. If Zach does not want the profile on the home screen after seeing it, hiding is one tap on the card.

## Not in scope, whoever asks

- The suggestion cards (item 65), the brief and profile verbs on the mini (item 175), the task sheet (item 72).
- A new verb for reading a mail thread (a home-server row, if needed).
- Sending any profile or brief text to a cloud model, a job or Telegram.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots; a chip of each kind opens its source. Zach checks the home screen on the simulator with the mini reachable and not reachable.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
