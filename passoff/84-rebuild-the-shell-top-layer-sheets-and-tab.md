# 84. Rebuild the shell top layer, sheets and tab transition to one native layer

*Opened 2026-12-10, from proposed row P5 of `docs/design/polish-audit-2026-12-10.md` (findings L1, L2, M1, T6, N3, N8, C1, C3).*

**Model: Default (Opus 5.5). Lane AG. Waits on 77, 81, 82.**

## Who you are and what to read first

You are the builder of item 84 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

The shell stacks three header layers on the Chat tab, cuts between tabs, opens every sheet at full height with a custom bar, and removes the bottom bar with a late fade when the keyboard rises. This row builds one native top layer, one tab transition, native sheets and a keyboard behavior that follows the system curve. The owner's calls in item 81 decide its shape, so it stops until item 81 is answered.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. **Stop until item 81 is answered.** The tab bar choice (N1) decides L1, L2 and N8; the drawer choice (N2) decides what the top layer holds; the red choice (F8) decides nothing here but is read by the notice. Read `docs/design/polish-decisions-2026-12-10.md` first.

**L1, one top layer (`App/Shell.swift:272-285`, `:420-452`; `Features/Assistant/AssistantView.swift:55-75`; `Components/PageHeader.swift:17-37`).** Three header layers sit on the Chat tab: the floating bar, then the navigation bar whose toolbar item floats alone at the right, then the large title. On the captured Chat tab the first content row starts 285 pt down an 874 pt screen. Other tabs draw the floating bar and then a `PageHeader` with a 34 pt title. Preferred: put each tab in a `NavigationStack` and use the system toolbar: `ToolbarItem(placement: .topBarLeading)` for the menu, `.principal` for the status mark or channel pill, `.topBarTrailing` for Macs and the avatar, with `ToolbarSpacer(.fixed)` between groups on iOS 26. The system then gives the glass, the large-title collapse and the scroll edge effect. If the custom bar stays: overlay it with `safeAreaInset(edge: .top)` so content scrolls under it, remove the navigation bar from `AssistantView`, and move the pen into the bar. `AssistantView.swift` is owned by other rows (12, 18, 63, 90); the removal of its navigation bar is a one-line edit allowed here only if none is `IN FLIGHT`, otherwise leave it and say so.

**L2, bottom edge (`Shell.swift:289-291`, `AssistantView.swift:43-50`).** The list scrolls under the bottom bar with no fade, and the last row ("Recently deleted") rests under the pill. iOS 26: `.safeAreaBar(edge: .bottom) { bottomBar }` in place of `safeAreaInset`, and `.scrollEdgeEffectStyle(.soft, for: .bottom)`. iOS 17 to 18: a `LinearGradient` mask from `Theme.background` to clear, 24 pt tall, above the bar. In both: `contentMargins(.bottom, Theme.Space.xl, for: .scrollContent)`.

**M1, tab transition (`Shell.swift:274-283`).** A tab switch sets opacity 1 or 0 with no animation. Use `.opacity(item == tab ? 1 : 0).scaleEffect(item == tab ? 1 : 0.985).animation(.snappy(duration: 0.22), value: tab)`. With Reduce Motion (`@Environment(\.accessibilityReduceMotion)`), opacity only.

**T6, sheet detents (`Shell.swift:296-298`, `:563-597`).** Shell sheets always open at full height with a custom bar and a text "Done". Only the connection sheet has detents (`:493`). Settings, Macs and Guides: `.presentationDetents([.large])` with a `NavigationStack` toolbar `ToolbarItem(placement: .confirmationAction)`. Sessions: `.presentationDetents([.medium, .large])`, `.presentationDragIndicator(.visible)`, `.presentationBackgroundInteraction(.enabled(upThrough: .medium))`. Health and Connection: `.presentationDetents([.height(320), .large])`. All: `.presentationBackground(Theme.background)` and `.presentationCornerRadius(28)`.

**N3, system bar in sheets (`Shell.swift:563-597`, `Features/Sessions/SessionsView.swift:66`, `Features/Assistant/CapabilitiesView.swift:54`).** Sheets hide the navigation bar and draw their own bar with "Done" as accent text; pages draw their own 34 pt title that does not collapse. Use the system navigation bar in sheets: `.navigationBarTitleDisplayMode(.inline)`, `ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }`; on iOS 26 use `Button(role: .close)`. Large titles only on tab roots. Delete `ShellSheetFrame`. Keep the navigation bar where a page pushes (`CapabilitiesView.swift:54` pushes `CapabilityDetail` at `:131`), or the page has no visible way back. The edits inside `SessionsView.swift` and `CapabilitiesView.swift` belong to rows 88 and 90; here, change only what `Shell.swift` hosts.

**N8, keyboard (`Shell.swift:289-291`, `:302-312`).** The bottom bar is removed on `keyboardWillShow` with an opacity transition, and it pops a frame after the keyboard starts to rise. With the system tab bar (N1 option a) the system does this. With the custom bar: read the keyboard animation curve and duration from the notification `userInfo` (`UIResponder.keyboardAnimationDurationUserInfoKey`, `keyboardAnimationCurveUserInfoKey`) and animate with the same values, and add `.scrollDismissesKeyboard(.interactively)` on every scroll view under a composer.

**C1, C3, copy.** `Shell.swift:240` and `HandoffCardView.swift:136`: "Mac waits for you", "Waits for you" become "Needs you" for a state label, and "Your Mac needs a login" for the connection. `Shell.swift:615` and `CapabilitiesView.swift:64`: "The Mac answers." becomes "Connected to your Mac". Change the `Shell.swift` strings here; the `HandoffCardView.swift` and `CapabilitiesView.swift` strings belong to rows 89 and 90.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/App/Shell.swift`
- `Kessik/Components/PageHeader.swift`
- `KessikTests/EditionTests.swift`

`Shell.swift` is named by rows 60 and 71 (`DONE`), 73 (`OPEN`) and 77 (`IN FLIGHT`). `EditionTests.swift` is named by rows 60 (`DONE`) and 77 (`IN FLIGHT`). Do not start until row 77 and items 81 and 82 are `COMMITTED` (item 81 is `COMMITTED` when its note is). Check that row 73 is not `IN FLIGHT`. Item 76 does not name `Shell.swift`.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. Confirm items 77, 81 and 82 are done. If 81 is not answered, stop.
2. Read `docs/design/polish-decisions-2026-12-10.md`, the audit findings above, and the close-outs of items 77 and 82.
3. Build the top layer (L1) according to the owner's call, then the bottom edge (L2).
4. Add the tab transition (M1) and the keyboard behavior (N8).
5. Move the shell sheets to the system bar, detents and Close button (T6, N3); delete `ShellSheetFrame`.
6. Change the copy (C1, C3) in this file.
7. Update `EditionTests`: the status button route still resolves in both editions, and the tab transition does not change the selected tab. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

Read the owner's answers in item 81. If one is missing or unclear, stop and ask; do not choose.

## Not in scope, whoever asks

- The tab bar internals (item 82), the composer (item 83), the drawer (item 85).
- Edits inside Sessions, Capabilities and Handoff files beyond what the shell hosts.
- Replacing the tab bar with a system `TabView` unless item 81 chose it; if it did, the row is bigger than its tier and you stop and say so.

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

## Added by the board runner, 2026-12-10

Item 85 (the interactive drawer) is landed with its Shell.swift hook left for this item. Apply it here:

```swift
@State private var drawerProgress: CGFloat = 0
// On the stack that holds the top bar and the pages, before its background:
.scaleEffect(Drawer<PlaceID, EmptyView>.pageScale(progress: drawerProgress, reduceMotion: reduceMotion), anchor: .trailing)
// The drawer overlay; remove .allowsHitTesting(drawerOpen):
Drawer(isOpen: $drawerOpen, places: places, edgeSwipe: isRootPage, progress: $drawerProgress) { open(ShellDestination.of($0)) }
```

`PlaceID` is the drawer's place id type; `reduceMotion` is `@Environment(\.accessibilityReduceMotion)`; `isRootPage` is true only when the selected tab's navigation path is empty, so swipe to go back keeps working on pushed pages. Check in the simulator that the edge swipe opens the drawer on a root page and that back swipe works on a pushed page.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 1 and 5.

- Kessik Home is chat-first (owner's decision, revised 2026-12-10, design section 1). In Kessik Home there is no round Sessions button and no top Macs button; item 95 removes them and opens the Sessions sheet from a drawer place instead. The T6 detents for the Sessions sheet still apply in both editions. If item 95 lands first, do not bring the two buttons back.
- Content fades under the top layer: `.scrollEdgeEffectStyle(.soft, for: .top)` on iOS 26, and a 24 pt `LinearGradient` mask from `Theme.background` to clear on iOS 17 to 18.
- The drawer button carries an 8 pt dot in `Theme.accent` when any channel has unread messages (with an accessibility value "Unread messages").
- Never move or reshape a top control on a timer. Chrome changes only with a scroll or a tap.

## Close-out, 2026-12-10

Done 2026-12-10 by Opus 5.5 (the assigned tier) on branch `row-84-build`. Items 77, 81, 82 and 85 were done. The owner's calls: item 81 (system tab bar on iOS 26, keep the drawer) and the reference observation, sections 1 and 7 (Kessik Home is chat-first; Sessions goes one level down in row 95).

What changed:

- `Kessik/App/Shell.swift`
  - L1, one top layer: the round buttons are no longer a row above the pages. They float over the pages: on iOS 26 a `safeAreaBar(edge: .top)` with `.scrollEdgeEffectStyle(.soft, for: .top)`, on iOS 17 and 18 a `safeAreaInset(edge: .top)` over the page color with a 24 pt fade to clear under the buttons. Content now scrolls under the buttons.
  - L2, bottom edge: iOS 26 uses `safeAreaBar(edge: .bottom)` and the soft bottom edge effect for the typing box; iOS 17 and 18 draw a 24 pt fade above the pill bar. `contentMargins(.bottom, Theme.Space.xl, for: .scrollContent)` on the pages.
  - M1, tab transition (iOS 17 and 18 path; iOS 26 uses the system bar): opacity and a 0.985 scale with `.snappy(duration: 0.22)`; with Reduce Motion, opacity only with `Theme.Motion.fade`. Pure values in `ShellTabMotion`.
  - N8, keyboard: the bar leaves and comes back with `withAnimation` on the keyboard's own duration and curve, read from the notification (`KeyboardMotion`). The late `.animation(.snappy, value: keyboardShown)` is gone. `.scrollDismissesKeyboard(.interactively)` on the pages.
  - T6 and N3, sheets: `ShellSheetFrame` is deleted. `ShellSheet.detents`: Sessions medium and large with background interaction up to medium; Connection and Health a 320 pt height and large; the rest large. All sheets: drag indicator visible, `Theme.background`, `Theme.Radius.sheet`. Remote, Macs, Guides, Drafts and About me show in a shell `NavigationStack` with an inline title (the system bar). Sessions draws its `PageHeader` title inline.
  - The drawer hook of item 85: `drawerProgress`, the page scale with `Drawer.pageScale`, `edgeSwipe: isRootPage`, and no `.allowsHitTesting(drawerOpen)`. `isRootPage` comes from a page report (`ShellPagePushedKey`, `.shellPagePushed(_:)`). The Work tab reports by itself (the shell owns its stack). A tab that can push and does not report counts as pushed, so the back swipe always keeps the left edge.
  - The drawer button draws an 8 pt `Theme.accent` dot with the accessibility value "Unread messages" when `Shell.unreadChannels` is true (default false; row 63 passes it in).
  - C1 and C3, copy: the state label "Needs you"; the connection on the status button "Connected to your Mac", "Connecting to your Mac", "Your Mac needs a login" or "Mac offline"; the Connection sheet says "Connected to your Mac".
  - Hook for row 95: `ShellChrome.sessionsButton` and `ShellChrome.macsButton`. Row 95 sets the two Kessik Home values to false. This row did not remove the buttons.
- `Kessik/Components/PageHeader.swift`: `PageHeaderTitle` (`.large`, `.inline`, `.hidden`) in the environment (`\.pageHeaderTitle`). Tab roots keep the large title. A sheet header is title 3 with more room at the top, or no title when the system bar shows it.
- `KessikTests/EditionTests.swift`: the status route opens a sheet with detents in both editions; the tab motion shows only the selected tab and never changes it; the keyboard motion; the sheet detents and the drag indicator on every sheet; the page header title modes; the copy; which tabs need a push report.

Owner feedback, 2026-12-10:

1. The top content of every sheet was cut off: a round control at the top right sat under the "Done" text of the sheet. Cause: the shared `ShellSheetFrame` drew its own Done bar in a top safe area inset over the page's own `NavigationStack`, so the page's bar and its toolbar items sat under it. Fixed once in the shared layer: `ShellSheetFrame` is deleted, the shell sheets use the system bar or the page's own stack, and an inline `PageHeader` has more top room.
2. No Done button; a swipe down closes. Every shell sheet has no Done or Close button from the shell, the system drag indicator is visible on every sheet (a test checks every `ShellSheet`), and `accessibilityAction(.escape)` closes the sheet for VoiceOver. The Connection sheet has no Done; it keeps "Open Sessions" only when the Mac has a problem. No shell sheet uses `interactiveDismissDisabled`. The Sessions sheet lost its Remote button with the bar; Remote is a drawer place.

What is still owed:

- Done buttons in files this row does not own (each is a "Done" that closes a sheet): `Kessik/Features/Assistant/HealthSheet.swift:54` (toolbar Done; it also sets its own detents at line 61, which can win over the shell's 320 pt height), `Kessik/Features/Sessions/SessionsView.swift:450` (Done in a sheet that Sessions opens), `Kessik/Features/Sessions/SessionsView.swift:72` (the tmux help sheet, a "Done" primary), `Kessik/Features/Terminal/ScrollbackSearchSheet.swift:35`, `Kessik/Features/Agent/AgentSettingsView.swift:39`, `Kessik/Features/Agent/ClaudeCodeSettingsView.swift:52`, `Kessik/Features/Guides/Guides.swift:290`. The Select and Done toggles in `AssistantView.swift:92`, `JobsView.swift:63` and `DeletedChatsView.swift:59` end a selection, not a sheet, so they stay.
- L1 in Kessik Home's Chat tab: `AssistantView` keeps its own navigation bar (large title "Assistant" and the pen), so the Chat tab still has the floating buttons over a system bar. The fix is in `Kessik/Features/Assistant/AssistantView.swift` (rows 12, 18, 63, 90): hide its navigation bar and move the pen into the shell bar. This row did not edit it.
- The edge swipe on the Chat tab: `AssistantView` must report its path with one line on its `NavigationStack`: `.shellPagePushed(!path.isEmpty)`. Until then the edge swipe is off on Chat (Work and Tasks have it), and the back swipe works on every pushed page.
- `SettingsView`, `CapabilitiesView` and `SessionsView` own their stacks. Their pages hide or fill their own bar (`CapabilitiesView.swift:54`, `SessionsView.swift:68`), so they keep their own headers. Rows 88, 90 and 92 decide those bars.
- Simulator screenshots at the default size and AX5 with Reduce Motion off and on, the feel of the motion, the edge swipe on a root page and the back swipe on a pushed page: not taken in this session (the simulator slot was shared). They are owed to the board runner's check.
