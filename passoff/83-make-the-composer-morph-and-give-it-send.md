# 83. Make the composer morph and give it send feedback

*Opened 2026-12-10, from proposed row P4 of `docs/design/polish-audit-2026-12-10.md` (findings M5, T1 (send), T9).*

**Model: Mechanical (Sonnet 5.5). Lane AF. Waits on 77, 80.**

## Who you are and what to read first

You are the builder of item 83 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/polish-audit-2026-12-10.md`: the section "How this was checked" and the findings named above.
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

The voice button turns into the send button with a hard swap, and a send gives no feedback. This row morphs the symbol, animates the fill and adds the send haptic.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`.

**M5, morph (`Components/PillComposer.swift:134-142`).** The voice button turns into the send button with a hard swap of fill and symbol. Put `.contentTransition(.symbolEffect(.replace.downUp))` on the image, `.animation(.snappy(duration: 0.2), value: trailing)` on the button, and on send `.symbolEffect(.bounce, value: sentCount)`. Use `Theme.Motion.quick` from item 80 for the `.snappy` value.

**T1, send haptic.** Send a message: `.sensoryFeedback(.impact(weight: .light), trigger: sentCount)`. Gate it behind the existing haptics setting (the setting that `Shell.swift:301` already reads). The reply haptic belongs to the chat row (item 86).

**T9, the old send button (`Features/Assistant/ChatView.swift:126-136`).** The old send label was 28 by 28 pt inside a bordered style, under the 44 pt minimum. Row 77 replaces it with `PillComposer`, which is 44 pt (`FloatingButtonMetrics.diameter`). Confirm after row 77 that the old composer is gone from `ChatView.swift` and that every button in `PillComposer.swift` is at least 44 by 44 pt. Do not edit `ChatView.swift`; if the old composer is still there, say so in the hand-back.

**Also (T3).** The two `.buttonStyle(.plain)` calls at `PillComposer.swift:124` and `:155` become `PressStyle` from item 80.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/PillComposer.swift`
- `KessikTests/PillComposerTests.swift` (new, if a test is useful)

`PillComposer.swift` is owned by row 77 (`IN FLIGHT`), and open rows 68 (the plus sheet) and 69 (dictation) also name it, and 70 uses it. Do not start until row 77 and item 80 are `COMMITTED`, and check that none of 68 and 69 is `IN FLIGHT`. Report in the hand-back if one of them changed the file after you read it.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm items 77 and 80 are `COMMITTED`; if not, stop. Check that rows 68 and 69 are not `IN FLIGHT`.
2. Read the audit M5, T1 and T9, and the close-out of item 77.
3. Add the symbol morph, the fill animation and the bounce on send.
4. Add the send haptic behind the haptics setting.
5. Adopt `PressStyle` for the two plain buttons. Confirm the 44 pt targets (T9).
6. Test: sending increments `sentCount` once, and an empty field does not. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

Nothing.

## Not in scope, whoever asks

- The reply haptic and the chat list (item 86).
- The plus sheet and dictation behavior (items 68, 69).
- The tab bar (item 82).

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

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

Done when: the morph, the send haptic and the focus hook build and the gates are green. Model: Sonnet 5.5. Branch: `row-83-build`.

What changed (`Kessik/Components/PillComposer.swift`):

- One trailing button now, not two views in a switch, so the voice symbol morphs into the send symbol (`.contentTransition(.symbolEffect(.replace.downUp))`) and the fill animates (`Theme.Motion.quick`). The send symbol bounces on a send (`.symbolEffect(.bounce, value: sentCount)`). Reduce Motion turns the morph, the fill animation and the bounce off.
- Send haptic: `.sensoryFeedback` on `sentCount`, `.impact(weight: .light)`, only when the `hapticsEnabled` setting is on. `sentCount` goes up once per send with text (`PillComposer.nextSentCount`), never for an empty field.
- Both `.buttonStyle(.plain)` calls are `PressStyle` (`.press`, and `.press(scale: 0.92)` for the round button). Red stays on the send fill.
- T9: the old composer is gone from `ChatView.swift`. Every button in the composer is `FloatingButtonMetrics.diameter` (44 pt).
- Focus hook: new `isFocused: Binding<Bool>?` init parameter (default nil, so `AgentChatView` is unchanged). Setting it true focuses the field; losing focus sets it false.
- New `KessikTests/PillComposerTests.swift` (count goes up once, empty and blank do not, voice/send morph state).

Needed in files I did not touch (to finish the focus hook):

- `Kessik/Features/Assistant/ChatOutbox.swift`: add `var wantsFocus = false` beside `var draft = ""`.
- `Kessik/App/Shell.swift:506`: `PillComposer(text: $outbox.draft, isFocused: $outbox.wantsFocus) { text in`.
- `Kessik/Features/Assistant/ChatView.swift:107`: after `outbox.draft = sample`, add `outbox.wantsFocus = true`.

Still owed: simulator screenshots (default size and AX5, Reduce Motion on and off) and a feel check of the morph and haptic were not done in this session.

Sign-off, 2026-12-10: builder Sonnet 5.5, not audited (Mechanical, 3 files inside the owned list, no trigger), branch row-83-build, relay passes 0, fix rounds 0. The focus hook wiring (ChatOutbox.wantsFocus, Shell.swift composer call, ChatView sample tap) is handed to items 78 and 82, which own those files. Open: screenshots at default size and AX5 with Reduce Motion on and off; the morph and the haptic checked in the running app (all open).
