# 59. Add the floating chrome components: round buttons, pill tab bar, pill composer, drawer

*Opened 2026-12-10, from design row D1 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane T. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 59 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.1 (the shell), section 5.3.0 (quick-reply chips only for the composer's place), section 9 (not verified), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. Kessik/App/RootView.swift (the tab shell today), Kessik/Components/ (the calm components), and `/Users/zachshort/Developer/zach-short/kessik/Kessik/Theme/Theme.swift` (the tokens) and `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md` section 6.1 (the calm practices).
4. `Kessik/Components/Composer.swift` if row 19 has landed (the chat composer today).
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

Zach wants the Kessik layout to move toward the layout of a cloud agent app he likes: round floating buttons at the top, a floating pill tab bar at the bottom, a large pill composer, and a drawer. This item builds the parts only. It does not move the app onto them (item 60 does that), so each part can be checked alone in previews and tests before the shell depends on it. Nothing here is a copy of another product: the look comes from Kessik's own `Theme`.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.1 of the design is the spec. Top: three round floating buttons (drawer at the left, a middle button, a capsule with a Macs button and an avatar at the right). Bottom: a floating pill tab bar and a separate round Sessions button at its trailing side. Composer: a large pill with +, the text field, a mic and a round voice button that becomes send when the field has text.
- Answer 1 (owner's call 1, 15:09 EST): yes for Kessik Home. Three tabs (Chat, Tasks, Work) in a floating pill bar, a round Sessions button, round top buttons with the channel pill, a drawer for channels. The components must therefore take their tabs, buttons and rows as data, so item 60 can use them for both editions.
- Floating chrome uses the system material on iOS 26 and Kessik's own `Theme` colors. All colors, space and radii come from `Theme` and `Theme.Space`. One accent only. Calm practices apply: one filled button per screen, no hairline-heavy borders.
- Not verified (design section 9): the iOS 26 `TabView` search-role tab and bottom accessory as a way to draw the round Sessions button and the composer. Context7 was not present when the design was written. Check it first. If the system API does not fit, draw the pill bar as an overlay and hide the system bar.
- The mic and voice buttons of the composer exist as slots that show only when a handler is passed in. Dictation (item 69) and voice mode (item 70) pass the handlers later. This item ships no speech code.
- These components live in `Kessik/Components/`, which the public edition compiles. They must not import anything from `Kessik/Features/Assistant`, which the public build excludes (project.yml).

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/FloatingButton.swift`
- `Kessik/Components/PillTabBar.swift`
- `Kessik/Components/PillComposer.swift`
- `Kessik/Components/Drawer.swift`
- `Kessik/Theme/Theme.swift`
- `KessikTests/FloatingChromeTests.swift`

`PillComposer.swift` is also named by items 68 and 69, in that order; they wait on this item. `Theme.swift` changes only if a token is missing: add the smallest token and say so in the close-out.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Check the iOS 26 SwiftUI `TabView` API first: the tab with the search role (a separate round trailing button) and the bottom accessory slot. Use Context7 for the SwiftUI docs. If Context7 is not present in your session, say so, and read the installed SDK's `.swiftinterface` for SwiftUI under the Xcode iOS 26 SDK instead. Do not answer from memory. Write the finding (system API fits, or overlay) in the close-out.
3. Build `FloatingButton`: a round button with the system material, a `Theme` tint, a minimum 44 pt hit area, an SF Symbol or a custom view, a badge option, and an accessibility label the caller must supply. Keep it free of any feature knowledge.
4. Build `PillTabBar`: a floating capsule with N tabs given as data (icon, label, badge), the selected tab in the accent, and a trailing slot for one extra round button. At AX5 the labels may drop and the icons stay; the accessibility label always stays.
5. Build `PillComposer`: a capsule with a leading + button, a multi-line text field (grows to a limit), an optional mic slot, and a trailing round button that is the voice button when the field is empty and the send button when it has text. The voice and mic slots show only when a handler is passed. Return `send(text)` through a closure; the composer never talks to a server.
6. Build `Drawer`: a slide-over from the left with a dimmed backdrop, the Kessik mark and name at the top, a first section slot (Channels, filled by item 63) and a second section of places given as data. Swipe or backdrop tap closes it. It is a container only.
7. Add `FloatingChromeTests`: the send and voice swap on empty and non-empty text; the mic slot is absent without a handler; tab selection and badge data; the drawer opens and closes by state; every button has an accessibility label.
8. Add SwiftUI previews of each part at the default size and at AX5, and take simulator screenshots from the previews or a scratch host (do not add a debug screen to the app).

## Ask before building

Nothing blocks. Answer 1 settled the shell for Kessik Home, and the public edition uses the same parts (item 60 decides how). If the iOS 26 check shows that the system tab bar cannot hold the three-tab layout and the round Sessions button, the overlay route is already approved by the design; say which route you took in the close-out.

## Not in scope, whoever asks

- Moving the app onto these parts (item 60), channels or their data (item 63), the + sheet (item 68), dictation (item 69), voice mode (item 70).
- Any change to `RootView.swift` or `KessikApp.swift`.
- Any copy of another product's name, logo or artwork.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate for this row: the Kessik gate, and the first step checks the iOS 26 TabView API in the docs. Zach checks the screenshots of the four parts.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
