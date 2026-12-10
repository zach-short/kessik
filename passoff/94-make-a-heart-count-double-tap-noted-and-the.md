# 94. Make a heart count: double tap, Noted, and the loved notes list

*Opened 2026-12-10, from section 3.4 of `docs/design/reference-observation-2026-12-10.md` (the owner's request).*

**Model: Mechanical (Sonnet 5.5). Lane AP. Waits on 86, /Users/zachshort/Developer/home-server/passoff/README.md item <TBD> (hearts and loved notes on the mini).**

## Who you are and what to read first

You are the builder of item 94 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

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

In the reference app a double tap hearts a message, and the owner is not sure the heart does anything. In Kessik it must count: the home agent studies what the owner hearts and keeps notes of what they love. The owner sees a small "Noted" when a note was made, and edits the notes in a list. The notes stay on the mini and only local models read them. Design section 3.4.

## What is fixed

Read these before changing anything. Do not relitigate them.

- A double tap on any message bubble, the owner's or the assistant's, toggles a heart: `.onTapGesture(count: 2)` on the bubble container. Link rows inside a bubble keep their own buttons, so a single tap on a link still works. Test in the simulator that a single tap on a link is not delayed past 0.3 s.
- The heart: a 16 pt `heart.fill` badge at the top trailing corner of an assistant bubble and the top leading corner of the owner's bubble, in `\.channelAccent` (item 63; `Theme.accent` until it lands). It appears with `.symbolEffect(.bounce, value: hearted)` and `.sensoryFeedback(.impact(weight: .light), trigger: hearted)`, behind the haptics setting (`SettingsKey.hapticsEnabled`). Under Reduce Motion it fades in with `Theme.Motion.fade`.
- The phone sends the `heart` verb with the message id and on or off. It sends no message text, because the mini already has it.
- The reply says whether the mini wrote or changed a note. Only then a caption "Noted" (`.appCaption`, `Theme.textSecondary`, a small `checkmark` before it) fades in under the bubble with `Theme.Motion.fade`, stays 4 s and fades out. A tap on it opens that note in the list. When no note was made, no caption shows. VoiceOver announces "Noted" once.
- A failed heart springs back out, gives `.sensoryFeedback(.error, ...)`, and shows the inline line "Could not save the heart. Tap to try again." under the bubble. A tap retries once. Nothing fails silently.
- A second double tap removes the heart and sends off. The note stays.
- The long-press menu of item 86 gets "Love" (or "Remove love" when hearted) as its first item with `Image(systemName: "heart")`, calling the same toggle.
- The list, `LovedNotesView`: About me (`FactsView`) gets one row "Things you love" with the count, which pushes the list. Each note shows its text, the day it was learned, and a link "From your heart on <day>" that scrolls the chat to the message when the message is still there. Edit in place with a `TextField` (at most 200 characters, the counter appears past 180) and save through the edit verb. Delete with a trailing swipe (`allowsFullSwipe: true`): the row dims to 0.4 in place with an outlined "Undo" capsule for 8 s, then the delete verb runs. No confirm dialog. Empty state: `ContentUnavailableView` with `heart`, the title "Nothing yet", and the line "Double tap a message you love. The assistant keeps a note of it here." Footer: "Learned on your Mac mini from the messages you heart. Only the local models there read this list."
- Privacy: the phone keeps the list in memory while the page is open and writes no copy to disk or to `UserDefaults`. No note goes into `send` text, a job, a card, a share sheet or a log. There is no "share with Claude" switch on a note.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/HeartReaction.swift` (new: the gesture, the badge, the caption, the verb call)
- `Kessik/Features/Assistant/LovedNotesView.swift` (new)
- `Kessik/Features/Assistant/ChatView.swift` (the hook on each bubble and the menu item, nothing else)
- `Kessik/Features/Assistant/FactsView.swift` (one row that pushes the list)
- `KessikTests/HeartTests.swift` (new)
- `project.yml` (the new test file in the two test lists, nothing else)

`ChatView.swift` is named by many open rows (12, 13, 19, 34, 42, 47, 48, 64, 65, 70, 72, 73, 86, 93, 95). `FactsView.swift` is named by rows 18, 58 and 90. Do not start while any of them is `IN FLIGHT`.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm item 86 and the home-server item are `DONE` or `COMMITTED`; if not, stop.
2. Read the home-server item's close-out for the verb names and the reply fields (`noted`, the note id). Do not invent fields.
3. Build `HeartReaction` and test it first: the verb gets the id only; "Noted" shows only when the reply says a note was made; a failure restores the old state.
4. Wire it into `ChatView` and add the menu item.
5. Build `LovedNotesView` with edit, swipe delete with Undo, the empty state and the footer, and the row in `FactsView`.
6. Tests: one double tap sends one `heart on`; a second sends `off`; a failed call leaves no heart; Undo within 8 s sends no delete; nothing writes a note to disk.

## Ask before building

**Owner's call F** (design section 7): a heart on the owner's own message also teaches. The recommendation is yes, and the phone sends both either way; the mini decides what it studies. Nothing else.

## Not in scope, whoever asks

- How the mini writes, merges or uses the notes (the home-server item).
- Any reaction other than the heart.
- Sending a note anywhere but the mini's own verbs.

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
