# 86. Make the chat feel instant: optimistic send, message transitions, bubble shape

*Opened 2026-12-10, from proposed row P7 of `docs/design/polish-audit-2026-12-10.md` (findings F1, F2, M4, M6, L10, T5 (messages)).*

**Model: Default (Opus 5.5). Lane AI. Waits on 77, 78, 80, 64, 65.**

## Who you are and what to read first

You are the builder of item 86 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

A message the person sends vanishes until the server returns it, replies arrive whole after a slow poll, messages appear with no transition and the typing dots tick like a clock. This row makes the Home chat feel instant. The bubble color part stops until item 81 is answered.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. `ChatView.swift` has many owners (see below). Read the file fresh after the rows ahead of you land.

**F1, optimistic send (`Features/Assistant/ChatView.swift:167-185`).** Send clears the field and the message shows only when a later poll returns it, so for up to a few seconds the person sees their text vanish. Append a local message at once with a pending id, then replace it when the server returns the real one. On failure mark the bubble "Not sent. Tap to try again" and keep the text. Append inside `withAnimation(Theme.Motion.settle)`; pending bubbles at `.opacity(0.7)`; on failure `.sensoryFeedback(.error, trigger: failedID)`. A pending message must never be sent twice: the retry reuses the same pending id, and the test proves a double tap sends once.

**F2, faster reveal (`ChatView.swift:187-203`).** A reply arrives whole after a 1.5 second poll. Poll at 400 ms for the first 5 s of a turn, then 1 s, then 1.5 s. Reveal the reply text over about 400 ms with a `TextRenderer` that fades lines in (iOS 18), or on iOS 17 animate `.opacity` and a 6 pt rise per paragraph. Add the reply haptic from audit T1: `.sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: lastReplyID)`.

**M4, transitions (`ChatView.swift:30-35`, scroll at `:148`).** New messages and the typing row appear with no transition, and the scroll then jumps with `easeOut(0.2)`. Each row: `.transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))`; append inside `withAnimation(.spring(duration: 0.35, bounce: 0.15))`. Keep the list pinned to the bottom with the scroll view, not a manual scroll: `.defaultScrollAnchor(.bottom)` and `.scrollPosition(id:anchor:)` (iOS 17); remove the manual `onChange` scroll call.

**M6, typing dots (`ChatView.swift:316-337`).** The dots step their opacity on a 350 ms timer with `easeInOut(0.2)`, which reads as a ticker. Use a continuous wave: `PhaseAnimator([0, 1, 2])` or `TimelineView(.animation)` with `sin`, offset `-2 * wave`, opacity `0.35 + 0.65 * wave`, period 0.9 s. Under Reduce Motion show three still dots. The agent mark (item 91) will replace the dots later; do not wait for it.

**L10, bubble shape (`ChatView.swift:296-311`).** The user bubble has even corners and can span the full width minus 56 pt. Assistant text runs the full width, over 45 characters of 17 pt text on a wide phone with 2 pt line spacing. Use a maximum width of 78 percent: `.containerRelativeFrame(.horizontal) { w, _ in w * 0.78 }` (as a maximum), `UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous)` for the user bubble, `.lineSpacing(4)` for assistant text. Radii use `Theme.Radius` from item 80. **The user bubble color stops until item 81 is answered.** The audit recommends neutral (`Theme.surfaceRaised`); a red bubble makes the person's own words look like an error. If item 81 is not answered, build the shape and leave the color as it is.

**T5, message context menu.** Message bubbles: `.contextMenu { Button("Copy", systemImage: "doc.on.doc") ...; Button("Select text", ...); ShareLink(...) }`. Copy, Select text, Share.

**Also (T3).** `ChatView.swift:110` `.buttonStyle(.plain)` becomes `RowPressStyle`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/ChatView.swift`
- `KessikTests/ChatSendTests.swift` (new)

`ChatView.swift` is named by open rows 12, 13, 19, 34, 42, 47, 48, 64, 65, 70, 72, 73 and 78, and by row 77 (`IN FLIGHT`). The audit says the chat rows wait for 64, 65 and 78; 12, 13, 19, 34, 42, 47, 48, 70, 72 and 73 are also open and share the file. Do not start while any of them is `IN FLIGHT`, and re-read the file after the last one lands. This row also reads `Theme.Motion` and `Theme.Radius` from item 80. New test files that use Assistant code go in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`; `project.yml` is not in this row's file list, so if the edit is needed, ask the board runner.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. Confirm items 77, 78 and 80 are `COMMITTED`; check rows 64 and 65 and the other owners above are not `IN FLIGHT`.
2. Read the audit F1, F2, M4, M6, L10 and T5, the close-outs of items 77 and 78, and `ChatView.swift`.
3. Build the optimistic send with pending ids, retry and failure state (F1). Test it first.
4. Add the message transitions and the bottom anchoring (M4); remove the manual scroll calls.
5. Change the poll schedule and the reveal (F2), and the reply haptic.
6. Replace the typing dots (M6).
7. Change the bubble shape and widths (L10). Do the color only if item 81 is answered.
8. Add the message context menu (T5). Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

The user bubble color: stop until item 81 is answered (the audit recommends neutral).

## Not in scope, whoever asks

- The public agent chat (item 87).
- Cards for jobs, drafts, facts and health (item 78).
- Streaming from the server; this row only changes the phone side.
- The agent mark (item 91).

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

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 3.1, 3.2, 3.5 and 5. These are the owner's binding statements for the chat.

- The reply lands as one block and grows out of the thinking bubble (design section 3.2; this replaces the F2 reveal above, and the poll schedule stays). The thinking bubble is a capsule about 56 by 36 pt that holds the wave of M6. When the reply arrives, the capsule and the reply card share `matchedGeometryEffect(id: "turn-\(turnID)", in: ns)`, so the frame springs to the card with `Theme.Motion.settle`; the wave fades out in the first 0.12 s. The text then draws with a `TextRenderer` (iOS 18): each line from opacity 0, scale 0.97 (leading anchor) and a 3 pt blur to its final state over 0.28 s, lines 0.04 s apart, lines past 12 at once. The last five words (or the last line, if shorter) appear one word at a time, 0.05 s apart, marked with a custom `TextAttribute`. iOS 17: opacity and a 6 pt rise per paragraph, the last words as a fade. Reduce Motion: a 0.2 s cross-fade at the final size. A tap on the card finishes the reveal. VoiceOver gets the whole reply at once.
- **Owner's call G**: keep the soft reply haptic of F2 behind the haptics setting. The recommendation is yes; the reference has none.
- The owner's bubble takes the channel color as a tint (design section 3.1): the fill and text from item 63's `ChannelPalette.swift` (`\.channelAccent`), falling back to `Theme.accent` with the same tint rule if item 63 has not landed. This answers the bubble color question above.
- Times on a sideways swipe (design section 3.5): times stay hidden in the stream. A horizontal drag moves every bubble toward the leading edge by up to 64 pt with the finger (rubber band past 64 pt at 0.3) and shows each time at the trailing edge, centered on its bubble (`.appCaption`, `.monospacedDigit()`, `Theme.textTertiary`, short time style). Release springs back with `Theme.Motion.settle` (`Theme.Motion.fade` under Reduce Motion). No haptic. The drag starts only after 12 pt with the horizontal part over 1.5 times the vertical: iOS 18 `UIGestureRecognizerRepresentable` with a `UIPanGestureRecognizer` that recognizes with the scroll view's pan; iOS 17 `.simultaneousGesture(DragGesture(minimumDistance: 12))`. **Owner's call B**: swipe left (recommended, because a swipe right from the edge opens the drawer); build left unless the owner says right. Each message's accessibility label always holds its time.
- Jump to bottom: a 44 pt glass circle with `arrow.down` at the trailing side above the composer, shown when the bottom is more than one screen away (`onScrollGeometryChange`, iOS 18; a bottom sentinel `onAppear` and `onDisappear` on iOS 17); a tap scrolls with `scrollPosition` and `Theme.Motion.standard`.
- A "New" divider above the first unread message, in the channel color, removed when the owner leaves the channel.
- T5's context menu uses `.contextMenu { } preview: { }` so the system lifts the bubble and blurs the rest. Leave the first slot for item 94's "Love" item.
- Kessik Home is chat-first (design section 1): the terminal cover in this file stays, and item 95 reaches it only from a job's detail link.
