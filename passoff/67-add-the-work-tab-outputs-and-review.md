# 67. Add the Work tab: outputs and review

*Opened 2026-12-10, from design row D9 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane W. Waits on 60, /Users/zachshort/Developer/home-server/passoff/README.md item 179, 44.**

## Who you are and what to read first

You are the builder of item 67 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.5 (Work: what jobs make), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. The close-outs of items 60, 179 (the outputs verb) and 44 (the diff sheet), and `Kessik/Features/Assistant/JobsView.swift`.
4. `Kessik/Features/Terminal/ReaderView.swift` (a document reader to reuse) and `Kessik/Features/Assistant/DiffSheet.swift`.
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

Jobs make commits, diffs, design documents and screenshots. A gallery of thumbnails fits screenshots and documents, but most outputs are diffs, so Work is one place for review: what needs Zach first, then what changed today, then everything recent with a filter.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.5, option (a), the recommendation and the answer to owner's call 1: a Work tab. Top: "Needs you" (jobs that wait, diffs to review). Then "Changed today" as a carousel of output cards (a document preview, a screenshot, or a diff stat card). Then Recent with a kind filter (All, Documents, Images, Code) and search. A tap opens the document reader, the image, or the diff sheet (row 44).
- It replaces the Jobs page: today's `JobsView` (Now and Done groups) becomes the Needs you part, and row 12 owns `JobsView.swift` before this item, so read its close-out first.
- Outputs come from the outputs verb (item 179). The phone never reads a path on a Mac itself; it asks the verb.
- The view follows the channel scope of item 63. In a project channel, Work shows that repo's outputs; in Everything it shows all, with a channel capsule on each card.
- States: loading (skeleton), empty (a short calm line), offline (shared connection state).
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/WorkView.swift`
- `Kessik/Features/Assistant/OutputCard.swift`
- `Kessik/Features/Assistant/JobsView.swift`

`JobsView.swift` is also owned by row 12 (earlier in lane C). This item changes it only to make it the Needs you section.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs of items 60, 179, 44 and row 12, then the files above.
3. Put the output model and the list call in `WorkView.swift`, not in `AssistantModels.swift`, which this item does not own.
4. Build `OutputCard` for the three kinds: a document preview, a screenshot, a diff stat card. Use `Theme` tokens, no new colors.
5. Build `WorkView`: Needs you, the Changed today carousel, Recent with the kind filter and search. Open a card into the reader, the image view or `DiffSheet`.
6. Change `JobsView` into the Needs you section, and host `WorkView` in the Work tab slot of item 60.
7. Take screenshots of each output kind, the empty state and the offline state, at the default size and AX5.

## Ask before building

Nothing. Answer 1 settled the Work tab.

## Not in scope, whoever asks

- The outputs verb (item 179), the diff sheet and Push, Ask for changes and Undo (row 44).
- Writing to any file on a Mac, or opening a path the verb did not return.
- A gallery for anything except what the verb returns.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots of each output kind.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, section 5. Kessik Home is chat-first (design section 1): Work shows what the agent made; a session or terminal is only a quiet link in a job's detail.

- The empty Work tab teaches by example: a card with one example request that types out letter by letter (0.04 s per character), holds 2.5 s, fades out, and the next one follows; four examples, written in this row, about the owner's own kinds of output (a design document, a screenshot, a code change), with no private project names. A tap on the example puts it in the composer. Reduce Motion: the examples show whole and change with a cross-fade every 4 s.
- A row of Work opens the thread of item 93 with its zoom once item 93 lands; until then it opens as today.
- Give a small accessor for the five newest outputs (title, kind, id) that item 97's jump list reads.
