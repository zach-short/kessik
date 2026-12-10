# 69. Add on-device dictation to the composer and the task field

*Opened 2026-12-10, from design row D17 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane X. Waits on 59, 68, 66.**

## Who you are and what to read first

You are the builder of item 69 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.10 (voice: dictation), section 13 (the voice set-up sheet), section 6 (privacy notes), section 9, and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Components/PillComposer.swift` (item 59 and 68 closed it), `Kessik/Features/Assistant/TasksView.swift` (item 66), and `project.yml`.
4. The Apple Speech framework docs for on-device recognition. Use Context7. If Context7 is not present in your session, say so, and read the installed SDK's Speech `.swiftinterface` instead; do not answer from memory.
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

Dictation puts a mic in the chat composer and in the "Add a task..." field. A tap starts recognition on the phone, the words appear in the field, Zach edits and sends. Nothing sends by itself. Any turn can touch mail, calendar, messages or facts, so recognition must run on the phone and never on a cloud speech service.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.10, dictation: a mic in the chat composer and in the task field. A tap starts on-device recognition; the words appear in the field; Zach edits and sends.
- Answer (owner's call 5): yes to all. Apple on-device recognition and on-device speech first; a local model on the mini only if quality is too low (item 182); never a cloud speech service. The app must refuse to start when on-device recognition is not available for the language, and never fall back to a server recognizer. Test that.
- Not verified (section 9): which iOS API to use, the older recognizer with the on-device flag or the newer speech analyzer. Check it first, in the docs, and write the choice and the reason in the close-out.
- Section 13, the voice set-up sheet: before the first voice use, a sheet with a mic icon, one sentence, a speech language picker and Continue. Kessik shows the same sheet before it asks iOS for the microphone and speech permissions, with the chosen language passed to on-device recognition. Offer only the languages for which on-device recognition is available.
- This item covers the dictation half of row 47 (App Shortcuts and on-device dictation). Row 47 stays as it is on the board; the board runner cuts its dictation half when this item lands. Do not edit row 47's files from this item.
- Dictation never approves anything. The text is a draft in a field, like typing.
- `project.yml` gets the microphone and speech recognition usage strings and nothing else from this item. `project.yml` is shared with rows 22, 40, 46 and items 59 to 76 that name it; they never run at the same time.
- `TasksView.swift` is added to this item's files for one reason: the task field's mic slot (left by item 66) gets the dictation button. Nothing else in that file changes.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/Dictation.swift`
- `Kessik/Components/PillComposer.swift`
- `project.yml`
- `Kessik/Features/Assistant/TasksView.swift`

`TasksView.swift` is not in the design's file list for this row; it is here because the design names the task field and that field lives in item 66's file. `PillComposer.swift` is also named by items 59 and 68, in that order.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Check the iOS speech API in the docs first, as above. Decide: the recognizer with the on-device flag, or the speech analyzer. Write it down.
3. Build `Dictation.swift`: a small service behind a protocol (so tests inject it) with `isAvailable(language)`, `start(language)`, `stop()` and a stream of partial text. `isAvailable` is true only when on-device recognition is supported for the language; `start` throws when it is not. There is no server path in the file.
4. Build the voice set-up sheet: the mic icon, one sentence (what stays on the phone), the language picker, Continue. Show it once, before the first permission request, and remember the language. Add the microphone and speech recognition usage strings to `project.yml`.
5. Build `DictationButton` and put it in the composer's mic slot (`PillComposer`) and in the task field's slot (`TasksView`). A tap starts, a second tap stops; the words appear in the field; the field is never sent by the mic.
6. Test: recognition is refused when on-device is not available (inject an unavailable service); the set-up sheet shows once; no send path exists in `Dictation.swift`. Take screenshots of the sheet and of the field while listening, at the default size and AX5.

## Ask before building

Nothing. Answer 5 settled voice. The only judgement is the API choice (step 1), which the docs decide.

## Not in scope, whoever asks

- Voice mode (item 70) and speech output.
- On-mini speech to text (item 182).
- Row 47's App Shortcuts half, and any edit of row 47's files.
- Any cloud speech service, in any fallback.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; the API check is done first; a test that recognition is refused when on-device is not available. Zach checks dictation on a real phone, because the simulator cannot judge recognition quality.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
