# 96. Move the shell to the system iOS 26 tab bar

*Opened 2026-12-10, from section 3.6 and the "do better" list (section 4) of `docs/design/reference-observation-2026-12-10.md`, and from the owner's answer 1 in item 81. Rows 82 and 84 both leave the system bar to "a later row"; this is that row.*

**Model: Default (Opus 5.5). Lane AG. Waits on 84, 82, 95.**

## Who you are and what to read first

You are the builder of item 96 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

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

The owner chose the system iOS 26 tab bar, icons only, with the chat box above it (item 81, answer 1). Item 82 builds only the iOS 17 to 18 path of the custom pill, and item 84 stops if it has to replace the bar, so no row builds the system bar. The reference app shows why it matters: its tab bar collapses while the person reads. It also shows what not to do: it expands again on a timer, so a control moved under the owner's finger and a tap meant for the composer hit a tab. The system bar minimizes on scroll and expands only on a scroll up.

## What is fixed

Read these before changing anything. Do not relitigate them.

- iOS 26 and later: `TabView(selection:)` with one `Tab(value:)` per tab. Kessik Home: Chat, Tasks, Work (no Sessions tab or round button: Kessik Home is chat-first, design section 1, and item 95 puts Sessions one level down in the drawer). Public edition: Sessions, and Remote when it is turned on.
- Icons only, as the owner chose. Keep each tab's title for accessibility; if the system bar draws titles under the icons, check in the simulator which of `Label` with `.labelStyle(.iconOnly)` or the tab's own label hides the title while VoiceOver still reads it, and write what you found in the close-out.
- `.tabBarMinimizeBehavior(.onScrollDown)` (iOS 26). Never re-expand the bar on a timer.
- The composer is the bottom accessory: `.tabViewBottomAccessory { PillComposer(...) }` (iOS 26), so it sits above the bar on every tab (item 77's rule) and moves into the minimized row with the bar. Read `@Environment(\.tabViewBottomAccessoryPlacement)` inside it and give `PillComposer` its compact form when the placement is `.inline`. The `PillComposer.swift` edit, if one is needed, is one parameter and is named in the close-out (item 83 is done; rows 68 and 69 are open on that file).
- The public edition's Sessions tab and any count that needs the owner use `.badge(_:)` on the `Tab`. Kessik Home's drawer button keeps its own unread dot (item 84).
- The notice that notifications are off (item 40's `NotificationsNotice`) shows inside the accessory area, above the composer, while a reply is pending, when item 40 has landed. If it has not, leave a named slot and say so.
- iOS 17 to 18 keep the custom `PillTabBar` from items 77 and 82, unchanged.
- No floating element covers another tab, and each floating element is checked at AX5 on every tab (the reference's floating voice card did this wrong).
- With the system bar the keyboard behavior of item 84 (N8) comes from the system; remove the custom keyboard code that item 84 kept for the custom bar on iOS 26 only.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/App/SystemTabShell.swift` (new: the iOS 26 shell)
- `Kessik/App/Shell.swift` (chooses the shell by OS version)
- `KessikTests/EditionTests.swift`

Overlaps: `Shell.swift` with rows 73, 84, 95 and 97; `EditionTests.swift` with rows 84 and 95. `PillComposer.swift` (one parameter, if needed) with rows 68 and 69. Do not start while any of them is `IN FLIGHT`.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. Confirm items 82, 84 and 95 are `DONE` or `COMMITTED`; if not, stop.
2. Read item 81's answers, the close-outs of items 77, 82, 83, 84 and 95, and the iOS 26 `TabView` API in the installed SDK (`TabView`, `Tab`, `tabBarMinimizeBehavior`, `tabViewBottomAccessory`, `TabViewBottomAccessoryPlacement`).
3. Build `SystemTabShell` for both editions, with the composer as the accessory and the minimize behavior.
4. Make `Shell` pick it on iOS 26 and keep the custom shell on iOS 17 to 18.
5. Tests in `EditionTests`: Kessik Home has exactly Chat, Tasks and Work; the public edition has Sessions (and Remote when on); a selection change keeps the selected tab.
6. Run the app on an iOS 26 or later simulator: scroll a long chat down and up, and confirm the bar minimizes and expands only with the scroll, and that the composer is reachable on every tab.

## Ask before building

Nothing. The owner chose the system bar. If the system bar cannot hold the composer as an accessory on every tab, stop and say so.

## Not in scope, whoever asks

- The long-press jump lists (item 97).
- The custom bar's iOS 17 to 18 path (item 82).
- The top layer and sheets (item 84).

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

## Added 2026-12-10, before the build: debts this row now owns

Items 95, 101 and 104 left three debts in the shell. This row owns `Shell.swift`, so it pays them. `AssistantView.swift` and `ChatView.swift` join "Files it owns" for the removals only.

1. **The top inset.** With a page's system navigation bar hidden under the shell, the page content does not start below the shell's floating top buttons. Items 101 and 104 added a fixed 52 pt stopgap: `.contentMargins(.top, 52, for: .scrollContent)` in `AssistantView.swift` and a 52 pt top padding from `FloatingButtonMetrics` in `ChatView.swift`. Make `ShellTopLayer` give every page the right top inset on every path (iOS 26 and later, and iOS 17 and 18), then remove both stopgaps. Proof: screenshots of the Chat tab top and an open chat's top, nothing under the floating buttons and no doubled gap.
2. **The edge swipe on a chat page.** With the chat page's navigation bar hidden (item 104), the edge swipe did not go back in the simulator. Make it go back as it does on every other pushed page (item 84), and say how you checked it; if the simulator cannot test an edge swipe, say so and name the code path.
3. **Item 95 F3.** With a hardware keyboard the typing box sits on the tab bar: `bottomLayer` needs bottom padding while `typing && !keyboardShown`.

The device-seen owner bugs come first: nothing may draw under the floating buttons on any page.

## Close-out, 2026-12-10

Done 2026-12-10 on Opus 5.5 (the board tier), branch `row-96-build`, as a delegated build. Simulator: iPhone 17, iOS 27.2, Kessik Home, no Mac paired. No launch-argument fixture was used, and none is in the commit.

### What changed and why

- `Kessik/App/SystemTabShell.swift` (new). On iOS 26 and later: `TabView(selection:)` with one `Tab(value:)` per tab, icons only, `.tabBarMinimizeBehavior(.onScrollDown)` and `.badge` per tab. Each tab's page carries the shell's top layer (the round buttons) and, in Kessik Home, the chat box in a bottom `safeAreaBar`. Only the selected tab draws a box, so one text field holds the draft.
- `Kessik/App/Shell.swift`. `pages` uses `SystemTabShell` on iOS 26 and the stacked pages with `PillTabBar` on iOS 17 and 18 (unchanged). The old `systemTabs`, `systemTabView`, `ComposerAccessory` and the 110 pt notice overlay are gone. The iOS 26 custom keyboard code is gone: the typing box now takes the place of the resting box in the same inset (`tabComposer`), so it rides the on-screen keyboard and stays above the tab bar with a hardware keyboard.
- `ShellTopLayer` now measures where the round buttons end, and a small UIKit bridge (`ShellNavigationInset`) gives each navigation stack inside the page `additionalSafeAreaInsets.top` for the part its own safe area does not hold (`ShellTopInset.extra`, never negative). Reason: SwiftUI safe-area modifiers outside a `NavigationStack` do not reach the stack's UIKit controller, so with the bar hidden the content, and with the bar shown the system bar and its Back button, drew under the buttons. The bridge only walks the page's child view controllers, so sheets and covers are never touched. It changes the inset only when it differs by more than 0.5 pt, so layout passes do not loop.
- The same bridge sets a delegate on each stack's edge swipe (`BackSwipe`). UIKit's own answer comes first and a yes from it stands; the shell adds a yes on a pushed page (more than one page, no transition running), which is where UIKit says no when the page hides its bar. Two traps found in the simulator, both now in the code comment: when the shell said no on a root page, the system tab bar stayed minimized after a scroll up; when the shell passed UIKit's other delegate answers on, the chat page swipe stopped again.
- `notificationsSlot`: an empty, named slot above the chat box for item 40's `NotificationsNotice`. Item 40 has not landed.
- `Kessik/Features/Assistant/AssistantView.swift` and `ChatView.swift`: the two 52 pt stopgaps of items 101 and 104 are removed. The top layer gives the room now.
- `KessikTests/EditionTests.swift`: the system bar shows exactly each edition's tabs (Home: Chat, Tasks, Work; public: Chat and Sessions, plus Remote when on); a selection change through the shell's binding keeps the selected tab; the top room is never doubled or negative.

### Label finding

`Image(systemName:)` with `.accessibilityLabel(title)` as the `Tab` label shows the icon only, with no title under it. VoiceOver was not run, so that it reads the title is from the code, not seen.

### Debts of this row

1. Top inset: fixed on every page seen. Nothing draws under the round buttons on the Chat tab, an open chat, the Work tab, a pushed page with a shown bar (Jobs from Chat) or Archived jobs. No doubled gap: the Chat tab title sits where the stopgap put it.
2. Chat page edge swipe: fixed and seen in the simulator (a swipe from x 2 pt pops the open chat). A pushed page with a shown bar also pops.
3. Item 95 F3: fixed. With the hardware keyboard the typing box sits above the tab bar.

### Screenshots

In `/private/tmp/claude-503/s/573776725330/scratchpad/shots/`: `row-96-before-chat.png` (main, with the stopgap), `row-96-chat-tab-dark.png`, `row-96-open-chat-dark.png`, `row-96-work-tab-dark.png`, `row-96-pushed-page.png`, `row-96-archived-jobs.png`, `row-96-tasks-tab-dark.png`, `row-96-settings-sheet.png`, `row-96-typing-hardware-keyboard.png`, `row-96-keyboard-rides.png`, `row-96-send-clears.png`, `row-96-chat-tab-ax5.png`, `row-96-scroll-down-minimized.png`, `row-96-scroll-up-expanded.png` (both AX5), `row-96-chat-tab-light.png`.

### Still owed, and not seen

- The composer is not the system `tabViewBottomAccessory`. Item 100 recorded the owner's choice of Kessik's own surface over the system glass, the SDK cannot remove the accessory's glass, and item 95 moved the box out of the accessory for that reason. So the box sits above the bar on every tab but does not fold into the minimized bar row. The owner should confirm this reading; the accessory is a small change in `SystemTabShell` if the owner wants it.
- Archived jobs does not go back by the edge swipe or by its Back button after one tap. It is the same on `main`. One tap on the `ArchivedJobsRoute` link in `JobsView.swift` makes the Work path hold two pages, and the stack is left in a transition. That file is not this row's, so it is owed by a row that owns `JobsView.swift`.
- `PillComposer.submit` clears the field again after a short delay, which can erase a draft that `ChatOutbox` put back (seen once, with no Mac). `PillComposer.swift` is not this row's (rows 68 and 69).
- `ChatOutbox.wantsFocus` is set by the chat page but nothing in the shell reads it, so the box does not take focus when asked on iOS 26.
- At the default text size the Chat list does not scroll, so a bar left minimized by an earlier scroll stays small until a tap. That is the system behavior.
- The public edition's Sessions badge passes 0: no count for it exists yet.
- Not seen: iOS 17 and 18 at run time (no simulator; the path compiles and is unchanged), the public edition at run time, Reduce Motion on (no iOS 26 code path reads it), VoiceOver, and a long real chat (no Mac; the scroll was checked on the Chat list at AX5).
- `scripts/check-public.sh` ran only its generic half: `Config/personal-words.txt` is in neither the worktree nor the main checkout.

## Audit and fix round, 2026-12-10

Audit by Opus 5.5: non-blocking. Gates green on the merge with main (Kessik 485 tests, only the known image test failing; Kessik Home 172, 0 failures; check-public clean). Fixed by the board session in this branch:

- A. `BackSwipe` with UIKit's own delegate gone answered yes on a root page and during a transition. Now only the shell's rule answers then.
- B. After a tab change with a hardware keyboard, the typing box stood without focus. A tab change now shows the box at rest.
- The shell's `contentMargins` and `scrollDismissesKeyboard` moved from the whole shell to each page (`scrollingPage`), so they no longer reach the chat box's text field or the pill bar, on either path.
- C. Two new tests passed against a broken `SystemTabShell` (the auditor ran the mutants). They are removed: one duplicated older tests, the other tested SwiftUI's binding. `testTheTopRoomIsNeverDoubled` stays.

Owed: the iOS 17 and 18 path was not run by anyone; a pushed page with a horizontal scroll view should be checked once on a device for the edge swipe; the Archived jobs page does not go back (same on main; `JobsView.swift`, fixed by the board session next).
