# 70. Add voice mode: hands free, same chat, approvals stay on screen

*Opened 2026-12-10, from design row D18 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane X. Waits on 69, 13.**

## Who you are and what to read first

You are the builder of item 70 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.10 (voice mode and approvals in voice mode), section 6 (privacy notes), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. The close-outs of items 69 (dictation), and row 13 (the question card).
4. `Kessik/Features/Assistant/ChatView.swift`, `AssistantLink.swift` and `AssistantModels.swift` (the `send`, `conv` and `turn` calls).
5. Apple AVFoundation docs for `AVSpeechSynthesizer`. Use Context7; if it is not present, say so and read the SDK interface.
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

Voice mode is a spoken conversation: Zach talks, Kessik sends when he stops, speaks the answer, and listens again. It is the same chat, so every turn lands in the chat as normal messages. The risk is approval: a spoken yes must never approve a job, a question card or a draft.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.10, voice mode: the round button at the right of the composer opens a full-screen calm view: the Kessik mark that pulses with the level of the voice, the last line of what Zach said, the last line of the answer, and two buttons, Mute and End. It listens, sends when Zach stops talking, speaks the answer, and listens again.
- A voice turn: the recognized text goes to `send` with the current conversation; Kessik polls `conv` and `turn` as the chat does; the reply text goes to the speech synthesizer. Topics and taint are the same as in the chat, because it is the same chat. A reply that holds a list is read as its first three lines, then "The rest is on screen."
- Voice never approves. When a turn makes a job card, a question card or a draft to send, the voice says "A card waits for your tap." and voice mode shows the card on screen with its normal buttons. A level 3 action needs the signed tap and a level 4 action needs Face ID, both on screen, as today (see item 56 for the key rules). A spoken "yes" does nothing to a card.
- Answer (owner's call 5): yes to all. Apple on-device recognition and speech, never a cloud speech service. Answers about mail, calendar and messages may be read aloud on the phone speaker.
- Voice mode refuses to start when on-device recognition is not available for the language (the guard of item 69). It never falls back to a server recognizer.
- The synthesizer is `AVSpeechSynthesizer` with a system voice. Personal Voice is out of scope: Zach has not asked for it, and this item adds no Settings control.
- `ChatView.swift` is added to this item's files for one reason: presenting the full-screen voice view from the voice button. Nothing else in it changes. `project.yml` is here for the new test file in the two test lists. `project.yml` is shared with rows 22, 40, 46 and items 59 to 76 that name it; they never run at the same time.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/VoiceMode.swift`
- `Kessik/Features/Assistant/SpeechOut.swift`
- `KessikTests/VoiceModeTests.swift`
- `Kessik/Features/Assistant/ChatView.swift`
- `project.yml`

`ChatView.swift` and `project.yml` are not in the design's list for this row. They are here for the two edits named in "What is fixed".

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs and the chat's send, conv and turn calls.
3. Build `SpeechOut.swift`: a small service over `AVSpeechSynthesizer` with start, stop, and a finished callback, behind a protocol so tests inject it. It reads the first three lines of a list reply, then says "The rest is on screen."
4. Build `VoiceMode.swift`: the state machine (listening, sending, waiting, speaking, muted, ended), using the dictation service of item 69 and `SpeechOut`. The turn text goes through the same `send` as typing, and the reply text comes from the same polling.
5. Make card handling explicit in the state machine: when the turn's reply carries a card (job, question, draft), say "A card waits for your tap.", show the card with its normal buttons, and do not listen for an answer to it. There is no transition from a recognized word to a card action.
6. Build the full-screen view: the pulsing mark, the two last lines, Mute and End. Present it from the voice button in `ChatView.swift`.
7. Test: no recognized text, however it is worded, calls an approve, allow, send or answer call on a card; a list reply is read as three lines and the closing sentence; voice mode refuses to start when recognition is unavailable. Run three turns in the simulator and note the result. Take screenshots at the default size and AX5.

## Ask before building

Nothing. Answer 5 settled voice, including reading mail answers aloud.

## Not in scope, whoever asks

- Dictation (item 69), speech on the mini (item 182), Personal Voice.
- Any spoken approval, in any form, for any action level.
- Any cloud speech service.
- Changes to the cards themselves.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; a test that no spoken input changes a card; a simulator run of three turns. Zach checks voice mode on a real phone.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 4 and 5.

- No floating card after a call (the owner's "do better" item). When voice mode ends, one line goes into the chat stream of the same topic: a `waveform` icon, "Voice conversation, 17 s". Nothing floats over the chat or any other tab. Check every element of voice mode at AX5 on every tab.
- **Owner's call E** (design section 7): voice mode runs inline over the chat instead of the full-screen view above. Inline means: the agent mark at 32 to 44 pt centered above the composer with a level line through it; the composer shortens; the mic becomes a mute circle and the voice button becomes an end circle (`xmark`); the chat stays readable, so a card that waits for a tap is in view. The recommendation is inline. Build the full-screen view only if the owner says so.
- Mute: the mute circle inverts and a caption under the mark says "Muted. The assistant cannot hear you." (`.appCaption`, `Theme.textSecondary`).
