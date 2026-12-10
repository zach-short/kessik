# 97. Add the long-press jump list to each tab

*Opened 2026-12-10, from section 3.6 of `docs/design/reference-observation-2026-12-10.md` (the owner's request).*

**Model: Default (Opus 5.5). Lane AQ. Waits on 96, 63, 66, 67, 88.**

## Who you are and what to read first

You are the builder of item 97 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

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

In the reference app each tab button has a long-press jump list for its own content: the task that needs the person, the channels, the recent made items, the sessions. The screen blurs, the pressed tab becomes a close button, the most urgent item sits nearest the thumb, and a "+" sits beside the close button where creating is common. The owner wants the same in Kessik. The owner also chose the system tab bar, which has no public long-press API on a tab item, so this row first finds out what the system bar allows.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Content, most urgent nearest the thumb:
  - Kessik Home, Chat: channels with a card that waits, then Everything (with its unread dot), then up to three recent channels, then "All channels" (opens the drawer).
  - Kessik Home, Tasks: jobs and tasks that need input (`Theme.warning`, `exclamationmark.circle.fill`), then up to three open tasks due today; "+" focuses "Add a task".
  - Kessik Home, Work: the five newest outputs, each with a kind icon and the title.
  - Public edition, Sessions: up to six sessions, Needs input nearest the thumb, each with its state line; "+" starts a new session.
  - Kessik Home has no Sessions tab or button (design section 1: sessions are one level down), so it has no Sessions jump list.
- What the SDK says (checked in the iOS 27.2 SDK): SwiftUI has `TabContent.contextMenu(menuItems:)` (iOS 18). UIKit exposes a tab's context menu only through the sidebar delegate (`UITabBarControllerSidebar`), and `UITab`, `UITabBar` and `UITabBarItem` have no menu or gesture API. So it is not known whether the iPhone's compact bottom bar shows a `Tab`'s context menu.
- Path A, if the simulator shows the menu on the compact bar: use `Tab(...).contextMenu { ... }` with the most urgent item first and `.menuOrder(.priority)`. Each item is a `Button` whose label has two `Text` views (title and state line) and an icon. "+" is the last item, "New task" or "New session".
- Path B, if it does not: never put a gesture over the system bar's private views. Use the native fallbacks: a `Menu(content:label:primaryAction:)` on the drawer button (a tap opens the drawer, a long press shows the Chat list); the public edition's Sessions list on its own Sessions control if that control is Kessik's own view; and a dynamic Home Screen quick action (`UIApplicationShortcutItem`) for the first job or task that needs input. **Owner's call D** covers path B against putting the custom bar back on iOS 26; the recommendation is path B.
- On Kessik's own buttons, and on the iOS 17 to 18 custom bar, where a custom overlay is possible, draw the glass pill form: `onLongPressGesture(minimumDuration: 0.35)` with `.sensoryFeedback(.impact(weight: .medium), trigger:)`; the page under `.blur(radius: 12)` and `Theme.scrim`; pills with `.glassEffect(.regular.interactive(), in: Capsule())` inside a `GlassEffectContainer` on iOS 26 and `.regularMaterial` with `floatingShadow()` on iOS 17 to 18; pills aligned toward the pressed button (leading for the first tab, centered for a middle tab, trailing for the last); rising from scale 0.9 at the button with `Theme.Motion.settle`, 0.025 s apart; the pressed button's symbol changing to `xmark` with `.contentTransition(.symbolEffect(.replace))`; a "+" circle beside it where the list has one; press and slide to a pill, release to open; a tap outside or on the close button closes. Reduce Motion: a fade only. VoiceOver: `.accessibilityAction(named:)` on the button opens the list. AX5: pills of at most two lines in a list that scrolls.
- The jump list only navigates. No item approves, starts or stops anything.
- Data: the lists read what the app already holds (channel scope of item 63, tasks of item 66, outputs of item 67, sessions of item 88 in the public edition). Do not add a verb.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/App/TabJumpList.swift` (new: the content per tab, as plain values)
- `Kessik/Components/JumpListOverlay.swift` (new: the glass pill form)
- `Kessik/App/SystemTabShell.swift` (path A or the path B menu, nothing else)
- `Kessik/App/Shell.swift` (the iOS 17 to 18 hook and the quick action, nothing else)
- `KessikTests/TabJumpListTests.swift` (new)

Overlaps: `SystemTabShell.swift` with row 96; `Shell.swift` with rows 73, 84, 95 and 96. Do not start while any of them is `IN FLIGHT`.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. Confirm each item in "Waits on" is `DONE` or `COMMITTED`; if not, stop.
2. Spike: on an iOS 26 or later iPhone simulator, put `.contextMenu` on one `Tab` of the system bar and long-press it. Write in the close-out whether a menu shows, and take a screenshot.
3. Ask the owner call D with what the spike showed, unless it is answered on the board.
4. Build `TabJumpList` as plain values and test the order first: needs input nearest the thumb, the caps (three channels, three tasks, five outputs, six sessions), and that an empty list shows only "+" or nothing.
5. Build path A or path B, and the glass pill overlay for Kessik's own buttons.
6. Run both editions and try each list with one hand.

## Ask before building

**Owner's call D**, after the spike in step 2.

## Not in scope, whoever asks

- Any gesture placed over the system tab bar's own views.
- A Sessions list in Kessik Home.
- New verbs or data.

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
