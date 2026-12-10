# Kessik UI audit, 2026-12-10

Read-only audit of `Kessik/App`, `Kessik/Components`, `Kessik/Theme` and `Kessik/Features` on branch `ui-audit-2026-12-10`. No Swift, project or config file was changed. The app was built and run on the iPhone 17 simulator (id `C445F084-49E2-47A7-8A61-BF26D1670EFC`), in dark theme, at the `large` and `extra-extra-large` text sizes. The Assistant and Remote tabs were turned on with `defaults write` in the simulator, because the code has no launch argument for a tab or a demo state. A dummy Mac (`tester@192.0.2.10`, an address that never answers) was saved in the simulator to reach the login states.

Screens seen on the simulator: Hosts, Sessions (no Mac, login form), Remote (not connected), Assistant home (no Mac, connecting, error), New chat (with and without the keyboard), Settings (top, bottom, keyboard up), and the terminal screen in its password state. Screens audited from code only, because they need a real Mac or the home assistant: the connected Sessions list, the folder picker, the session-started card, a live terminal with its key bar, tools menu and sheets, Jobs, Shadow drafts, About me with facts, Server health, a chat with messages and hand-off cards, the connected Remote pad, and the Settings sub-screens.

## Verdict

The cut-off content has one cause: the floating tab bar is attached outside each tab's `NavigationStack`, and the stacks do not pass its height to their scroll views or pushed screens.
The worst result is in Assistant > New chat, where the bar covers the message field and the Send button, with and without the keyboard. The "second pill" behind the bar is that message field.
The bar also rides on top of the keyboard on every screen with a text field, and the last rows of Assistant, Settings and (by the same code path) Hosts and Sessions stop under it.
The rest is drift: 8 corner radii, 9 fixed font sizes, 3 button systems and 2 accent colors, with the same card drawn by hand in 6 places.
One shell fix removes defects 1 to 4. The calm pass after it is mostly deletion and token use, with design decisions only in the Assistant home, Hosts and Settings.

## Defects

Most severe first. "Verified" means the defect is in a screenshot in this folder. "From code" means it was read in the source and not seen on screen.

1. **The tab bar covers the chat composer.** Verified (`02-new-chat.png`, `03-new-chat-keyboard.png`).
   `Kessik/App/RootView.swift:83-86`, `Kessik/Features/Assistant/ChatView.swift:45` and `:118-142`.
   What the user sees: on Assistant > New chat the message field and the green Send button sit exactly behind the tab bar. Only the two ends of the field show, as a second pill shape left and right of the bar. With the keyboard up, the bar moves up with it and still covers the field, so the typed text is not visible and Send shows only as a green sliver at the right edge.
   Why: `RootView` adds the bar with `.safeAreaInset(edge: .bottom)` on the `ZStack` that holds the tab. `AssistantView` wraps its content in a `NavigationStack`, and the pushed `ChatView` does not receive that inset, so its own `.safeAreaInset(edge: .bottom) { composer }` places the composer at the bottom of the screen, where the bar already is. The Remote tab has no `NavigationStack` and respects the inset (`04-remote.png`), which isolates the cause.
   Smallest correct fix: hide the tab bar while `ChatView` is on screen, so the composer owns the bottom edge. Add an environment action next to `showTab` (for example `setTabBarHidden`), call it from `ChatView` in `onAppear` and `onDisappear`, and have `RootView` skip the bar when it is set. If the app moves to the system `TabView` (see the plan), this becomes `.toolbar(.hidden, for: .tabBar)` on `ChatView`.

2. **The last content of a tab stops under the tab bar.** Verified for Assistant (`01-assistant-bottom.png`) and Settings (`06-settings-bottom.png`). From code for Hosts, Sessions and the pushed Jobs, Shadow drafts, About me, Changelog, Guides, Font, Key bar and Snippets screens, which have the same structure.
   `Kessik/App/RootView.swift:83-86`; the affected scroll views are `AssistantView.swift:29-40`, `SettingsView.swift:42-153`, `HostsView.swift:11-36`, `SessionsView.swift:41-51`.
   What the user sees: at the end of the scroll, the "Recent chats" card on Assistant and the "Kessik, Version" row in Settings rest behind the bar and cannot be pulled clear. The scroll indicator also runs behind the bar.
   Why: the same missing inset as defect 1. The scroll views inside each `NavigationStack` end at the home-indicator safe area and know nothing about the 58-point bar. `AssistantView.swift:39` adds 24 points of bottom padding, which is less than the bar, and `AssistantView.swift:74` hardcodes `.padding(.bottom, 80)` to lift its toast over the bar, which shows the inset was already known to be missing.
   Smallest correct fix: give the bar one published height and apply it inside the stacks. Add a shared modifier, for example `tabBarClearance()`, that is `.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: PillTabBar.clearance) }`, and put it on the root scroll view of each tab and on each pushed destination. Then draw the bar in `RootView` as an `.overlay(alignment: .bottom)`. Delete the `80` in `AssistantView.swift:74`.

3. **The tab bar rides on top of the keyboard.** Verified (`05-settings-keyboard.png`, `03-new-chat-keyboard.png`).
   `Kessik/App/RootView.swift:83-86`.
   What the user sees: when a text field has focus (Settings > Mac, Hosts quick connect, the Sessions password, the chat), the bar sits directly above the keyboard and hides a further 58 points of the form. In Settings it covers the row below the one being edited.
   Why: a `safeAreaInset` view follows the keyboard safe area, and nothing hides the bar while a field is being edited.
   Smallest correct fix: after the change in defect 2, add `.ignoresSafeArea(.keyboard, edges: .bottom)` to the bar overlay, so the keyboard covers the bar.

4. **The selected tab label truncates at larger text sizes.** Verified (`09-hosts-xxl.png`: the label reads "Hos..." at extra-extra-large, with free space on both sides of the bar).
   `Kessik/Components/PillTabBar.swift:16-27`.
   What the user sees: the active tab shows a cut label after a tab change. At the same size the bar with "Assistant" selected is 6 points from each screen edge (`08-assistant-xxl.png`), so the accessibility sizes cannot fit.
   Why: the label `Text` has no `fixedSize`, so it can be compressed during the insert transition, and the bar has no upper limit on Dynamic Type. The exact trigger of the compression was not isolated.
   Smallest correct fix: `.lineLimit(1).fixedSize()` on the label and `.dynamicTypeSize(...DynamicTypeSize.xLarge)` on the bar. A tab bar is chrome, and the accessibility label already names each tab.

5. **The repo sync is skipped in silence, and the assistant then tells the user to open the tab they are in.** From code, and seen on the owner's phone on 2026-12-09.
   `Kessik/Features/Assistant/AssistantView.swift:230-236`.
   What the user sees: the assistant answers that kessik is not in its repo list yet and asks the user to open the Assistant tab, while the user is in that tab. That sentence comes from `brain.py` in the home-server repository, which is outside this repository.
   Why: `syncRepos` starts with `guard link.state == .connected`. The Assistant tab logs in with its own client as the assistant user, so it works without the Sessions login, but the repo list is read over the Sessions login. That login opens only from `ConnectCard.onAppear` (`SessionsView.swift:264-266`) and `RemoteView.swift:54`. The app launches on Hosts, so a user who goes straight to Assistant never opens it, the guard returns, and nothing on screen says the sync did not run.
   Smallest correct fix, both parts in `AssistantView.swift`: (a) replace the state check with `guard (try? await link.ensureConnected()) != nil`, which logs in with the key or the saved password when one exists (`MacLink.swift:70-81`) and still returns quietly when the Mac needs a typed password. (b) keep the result in a `@State` flag and, when the sync did not run, show one line under the header, such as "Repo list not sent. Log in on the Sessions tab.", with a button that calls `showTab(.sessions)`. One side effect to accept or avoid: with a Secure Enclave key or the Face ID lock on, part (a) asks for Face ID when the Assistant tab opens. If that is unwanted, ship part (b) alone. The wording in `brain.py` should also change, in its own repository.

6. **The terminal key bar shows over the password prompt, and two views ask for the keyboard.** Verified for the visual (`10-terminal-password-xxl.png`). The focus race is from code.
   `Kessik/Features/Terminal/TerminalHostView.swift:62`, `Kessik/Features/Terminal/TerminalScreen.swift:67-68` and `:416`.
   What the user sees: on "Password for tester" the keyboard carries the esc, ctrl, tab, write, copy and paste keys, which do nothing useful for a password. The reply chips ("Continue", "Yes") also show, dimmed, above the card.
   Why: the terminal view is created in every state, hidden with opacity 0, and calls `becomeFirstResponder()` as soon as it is made. The password card sets `passwordFocused = true` in the same frame. Which one keeps the keyboard depends on timing, and the key bar is the terminal's input accessory.
   Smallest correct fix: call `becomeFirstResponder()` only when `session.state == .connected` (move it from `makeUIView` to an `onChange(of: session.state)` in `TerminalScreen`), and show `replyBar` only when connected in place of dimming it (`TerminalScreen.swift:62-64`, `:308-309`).

7. **The terminal status line cuts the address first.** Verified (`10-terminal-password-xxl.png`: "tester@192.0..." at extra-extra-large).
   `Kessik/Features/Terminal/TerminalScreen.swift:141-172`.
   What the user sees: the host address is truncated at the tail while "Not connected" keeps its full width. With a session title present there are two truncating mono labels side by side, plus the state text and two buttons.
   Why: the address and title have `lineLimit(1)` with default priority, and the state `Text` has no limit, so the labels that identify the session give way first. The close and tools buttons are 32 by 32 points (`:149`, `:200`), under the 44-point minimum target.
   Smallest correct fix: show the title alone when there is one (the address is already on the Sessions screen), use `.truncationMode(.middle)` on the address, drop the state text when the dot already says "connected" and keep it only for the other states, and give both buttons a 44-point `contentShape`.

8. **Chips and tiles cannot wrap.** From code.
   `Kessik/Features/Assistant/HandoffCardView.swift:37-40`, `Kessik/Features/Assistant/JobsView.swift:66-73`, `Kessik/Features/Assistant/AssistantStyle.swift:44-53`, `Kessik/Features/Assistant/AssistantView.swift:287-290`.
   What the user would see: a long repo name next to the "tier, model" chip, or two chips plus a time in the Jobs row, compete in one `HStack`. `Chip` has no line limit, so its text wraps to two lines inside a capsule. The tile detail has `lineLimit(1)`, so "Mail loop in shadow" or "3 waiting for you" can end in an ellipsis in a half-width tile at large text.
   Smallest correct fix: `lineLimit(1)` plus `.truncationMode(.middle)` in `Chip`, put the chip rows in `ViewThatFits` with a vertical fallback, and allow two lines in the tile detail.

9. **Fixed heights on text rows.** From code. At extra-extra-large these rows still fit (`07-sessions-login.png` and the same screen at that size), so this affects the accessibility sizes only.
   `Kessik/Features/Sessions/SessionsView.swift:316` and `:334`, `Kessik/Features/Terminal/TerminalScreen.swift:403` and `:298`, `Kessik/Components/CommandBar.swift:23`, `Kessik/Features/Terminal/MenuOptionBar.swift:45`, `Kessik/Features/Assistant/DraftsView.swift:23`.
   Why: `.frame(height: 44)`, `.frame(height: 46)` and `.frame(height: 32)` hold text that scales, and `DraftsView` uses a fixed 44-point font that does not scale.
   Smallest correct fix: `minHeight` in place of `height`, and a text style (`.largeTitle`) in place of the fixed size.

10. **A horizontal swipe changes tabs on top of other horizontal gestures.** From code. One attempt to reproduce it did not: the back swipe from New chat popped the chat and the tab did not change.
    `Kessik/App/RootView.swift:51-65` and `:81`, against `Kessik/Features/Sessions/SessionsView.swift:536-546` and `Kessik/Features/Assistant/FactsView.swift:52-54`.
    Why it is a risk: the page swipe is a `simultaneousGesture` on the whole root with a distance check and no speed check, although its comment says "fast enough". A swipe to delete on a session row or a fact that travels more than 80 points also satisfies it.
    Smallest correct fix: remove the page swipe. The bar is one tap away, and the system `TabView` does not page by swipe either. If it stays, add the speed check the comment describes and turn it off while a row is open.

11. **Two list styles in one tab.** From code.
    `Kessik/Features/Assistant/HealthSheet.swift:14`, `Kessik/Features/Assistant/FactsView.swift:26-60`.
    What the user would see: Jobs and Shadow drafts are card stacks on `Theme.background`, while About me and Server health are system grouped lists. `HealthSheet` does not hide the list background, so its sheet uses the system grouped color and the rest of the app uses the Theme color.
    Smallest correct fix: `.scrollContentBackground(.hidden).background(Theme.background)` and `.listRowBackground(Theme.surface)` on both, as `FolderPicker.swift:24` and `:45-46` already do.

12. **Small visual slips.** Verified.
    The loading spinner on the Assistant header is coral next to a green status system (`08-assistant-xxl.png`, `AssistantView.swift:95`, because the app tint is `Theme.accent`). The Keychain toggle in the Sessions login card reaches 3 points past the fields above it (`07-sessions-login.png`, `SessionsView.swift:349`). The error state says the same thing twice, once in the status line and once in a card (`11-assistant-error.png`, `AssistantView.swift:32` and `:185`). The Sessions login puts cards inside a card (`SessionsView.swift:262-263`, `:317`, `:335`).

## Simplification plan

### The calm system

The app already has the start of one in `Theme.swift`: one background, two surfaces, one stroke, three text levels, one card modifier. The plan is to finish it and delete what bypasses it. Current drift, counted with grep over `Features` and `Components`: corner radii 5, 10, 12, 14, 18, 20, 22 and 28; fixed font sizes 11, 12, 13, 15, 16, 17, 18, 19 and 44; paddings 5, 10, 12, 14, 16, 18, 20 and 24; and three button systems (`.borderedProminent` and `.bordered`, `FilledButtonStyle` and `QuietButtonStyle`, and hand-drawn capsules).

Spacing. One scale in `Theme`: 4, 8, 12, 16, 24. Screen margin 16. Card padding 16. Gap between cards 12. Gap between sections 24. Remove 5, 10, 14, 18 and 20.

Type. Text styles only, so every label follows Dynamic Type: `.largeTitle` bold for the tab title, `.headline` for a card or row title, `.subheadline` for body text in cards, `.footnote` for help text, `.caption` for meta such as times. `Theme.mono` is for text that comes from the Mac (hostnames, paths, session names, commands) and nothing else. Icons take the font of the text next to them. No `.system(size:)` outside the UIKit key bar.

Color. `Theme.accent` (coral) is for actions: buttons, links, the active state. `Theme.online` (green) is for state only: a connected dot, a "running" tag. `Theme.warning` is for problems. The Assistant screens now use green as a second action color (`AssistantStyle.accent`), which gives the app two brands. Set `AssistantStyle.accent` to `Theme.accent`, or delete it, and make the user chat bubble a neutral raised surface or coral.

Shapes. Two radii: 14 (`Theme.corner`) for cards, fields and tiles, and a capsule for pills, chips and buttons. Icon wells use 10. Remove 12, 18, 20, 22 and 28.

One card. `.card()` is the only card. Six places draw the same fill and stroke by hand (`AssistantView.swift:127`, `HandoffCardView.swift:85`, `ChatView.swift:125` and `:326`, `ScrollbackSearchSheet.swift:126`, `RemoteView.swift:190`). Give `card()` an optional `tint` argument for the two cards that need a colored stroke (the New Claude session button and a proposed hand-off card). No card inside a card: inside a card, a field is a plain row with a divider.

One list row. A shared `Row` view in `Components`: a 40-point icon well, a title, one mono or secondary line, and a trailing slot. `HostCard`, `SessionRow`, `SnippetRow`, `DraftRow` and the Jobs row are five copies of it with small differences.

One button set. Primary: `.borderedProminent`, `.controlSize(.large)`, full width, at most one per screen or card. Secondary: `.bordered` with the primary text color. Tertiary: a plain text button in accent. Delete `FilledButtonStyle` and `QuietButtonStyle`.

One notice. `NoticeCard` (Sessions), `InlineError` (Assistant), `RemoteNotice` (Remote) and the hand-built labels in `TailscaleOffer` and `ConnectCard` are the same thing: an icon, a message and an optional action. Keep one, in `Components`. Move `SectionLabel` from `HostsView.swift` to `Components` as well, because five features use it.

### The tab bar

The custom bar is the source of defects 1 to 4 and 10. Two options, and the first lane should prototype the first before choosing.

Option A, the system `TabView`. On iOS 26 and later it draws a floating capsule bar by itself, it gives every stack the correct inset, it stays under the keyboard, and `ChatView` can hide it with one modifier. `RootView` loses the `ZStack` switch, the page swipe and the inset. `PillTabBar.swift` is deleted. On iOS 17 and 18 the bar is the standard full-width one, which is acceptable for a deployment target the owner does not use daily. This was not built or seen in this audit.

Option B, keep the pill. Apply the fixes in defects 1 to 4 as written: an overlay that ignores the keyboard, a `tabBarClearance()` modifier inside each stack, a hide switch for the chat, a Dynamic Type limit, and no page swipe. Replace the hand-made material, stroke and 20-point shadow with one quiet treatment (material plus stroke, no shadow).

### Per screen

Hosts. The tab repeats two other places: the Macs list in Settings and the Mac that Sessions uses. The README does not describe a Hosts tab in "What it does", and what it adds is a plain SSH shell without tmux and the quick-connect field. Recommended: remove the tab, make Sessions the first tab, and keep both functions in Sessions (see next). The app then opens on the screen where the work is, which also opens the Sessions login at launch and removes the main trigger of defect 5. This is an owner decision, because it removes a tab.

Sessions. Put the active Mac in the header as a menu (name, status dot, switch Mac, "Open a shell", "Connect to another host", Refresh, Disconnect), which replaces the Hosts list, the quick-connect field and the "More" menu. Shorten the New Claude session subtitle to "Pick a folder". Flatten the login card: one card with the address row, the password field and the Connect button as plain rows, and move "Save password in Keychain" out of it, because Settings > Passwords already holds that switch. Keep `ConnectingAnimation` only while connecting. Rename the "tmux sessions" label to "Sessions". Keep the swipe and the context menu to kill a session, and drop the custom `SwipeToDelete` if the list moves to a `List` with `swipeActions`.

Terminal. Apply defects 6 and 7. The status line becomes: close, dot, title, tools. Hide reply chips until connected. The tools menu and the key bar keep every function in the README.

Remote. The layout is sound and it is the one tab without inset problems. Changes: radius 28 to 14, show the pad hint only until the first touch, and use the shared notice.

Assistant home. Five sections compete: a time-of-day greeting, a status line, a large Ask card, a grid of five tiles and the recent chats. Recommended: a normal large title "Assistant" with the status line under it, the Ask card reduced to one row or replaced by the toolbar button that already does the same thing (`AssistantView.swift:46` and `:102` are duplicates), and the five tiles turned into one grouped list of rows (Jobs with its count, Shadow drafts, About me, Server health, Send digest), in the shared `Row`. Show an error once. All five destinations stay.

Chat. Composer fix from defect 1. Starter prompts as four plain rows in one card. Bubbles at radius 14 with the neutral or coral fill.

Jobs, Shadow drafts, About me, Server health. One list style for all four (defect 11), the shared `Row`, chips that truncate (defect 8), and a text style for the drafts count (defect 9).

Settings. The root is one scroll of 13 sections, and 9 of them carry a footer paragraph. Recommended root, with every current setting kept one level down: Macs; Appearance (theme, terminal colors, cursor, font, text size and the preview line); Terminal (key bar, snippets, haptics); Tabs (Remote and Assistant switches, each opening its own detail with the setup text); Security (SSH key, passwords, Face ID); About (guides, changelog, version). Move the long explanations into the detail screens and keep root footers to one line or none. The SSH key section shows up to 9 rows at once (`SettingsView.swift:171-214`): keep the key, its fingerprint and "Add to Mac" visible, and move Copy, Share, New key, Import and Delete into one "Manage key" menu. Guides stay reachable from the Sessions help buttons.

## Build order

Lane 1 lands first, because it defines the tokens and the tab bar contract that the other lanes use. Lanes 2 to 6 then run in parallel. No file is in two lanes. Shared pieces that now live in a feature file (`SectionLabel` in `HostsView.swift`, `NoticeCard` in `SessionsView.swift`, the button styles and `InlineError` in `AssistantStyle.swift`) are created under their final names in lane 1 as new files in `Components`, and the lane that owns the old file deletes the old copy, so lane 1 must use names that do not collide until then (or the old copies are deleted in the same merge).

| Lane | Scope | Files | Model |
|---|---|---|---|
| 1. Shell and tokens | Defects 1 to 4 and 10 on the shell side, tab bar option A or B, spacing and radius tokens, `card(tint:)`, shared `Row`, notice, section label, `tabBarClearance()` and the hide switch | `Kessik/App/RootView.swift`, `Kessik/Components/PillTabBar.swift`, `Kessik/Theme/Theme.swift`, new files in `Kessik/Components/` | Opus |
| 2. Assistant | Defects 1 (chat side), 5, 8, 11 and 12, green to one accent, home simplification, shared row and buttons | every file in `Kessik/Features/Assistant/` | Opus |
| 3. Hosts and Sessions | Hosts merge (after the owner decides), login card, Mac menu, shared row and notice, defect 9 for these files | `Kessik/Features/Hosts/HostsView.swift`, every file in `Kessik/Features/Sessions/`, `Kessik/Components/CommandBar.swift`, `Kessik/Components/EmptyState.swift`, `Kessik/Components/ConnectingAnimation.swift` | Opus if the tab is merged, Sonnet if it only gets the token sweep |
| 4. Terminal | Defects 6, 7 and 9 for these files, card and radius tokens in the sheets | every file in `Kessik/Features/Terminal/` | Sonnet |
| 5. Settings and Guides | Regroup the root, key menu, footers, tokens in Changelog and Guides. `Guides.swift` text must still match the labels the other lanes change, so this lane runs its text check last | every file in `Kessik/Features/Settings/`, `Kessik/Features/Guides/Guides.swift` | Opus |
| 6. Remote | Radius token, hint, shared notice | `Kessik/Features/Remote/RemoteView.swift`, `Kessik/Features/Remote/Trackpad.swift` | Haiku |

`AssistantSection` lives in `Features/Assistant` and `RemoteSection` in `RemoteView.swift`, so lane 5 only moves where `SettingsView` places them and does not edit them. The `README.md` section on Sessions, Remote and Settings names labels and tabs, so the lane that renames a label updates the README text for it, and lane 3 owns the README if the Hosts tab goes.

## Screenshots

| File | Shows |
|---|---|
| `01-assistant-bottom.png` | Assistant at the end of its scroll: "Recent chats" under the bar |
| `02-new-chat.png` | New chat: the composer behind the bar, the "second pill" |
| `03-new-chat-keyboard.png` | New chat with the keyboard: the bar over the composer |
| `04-remote.png` | Remote: the one tab that respects the inset |
| `05-settings-keyboard.png` | Settings with the keyboard: the bar over the form |
| `06-settings-bottom.png` | Settings at the end of its scroll: the version row under the bar |
| `07-sessions-login.png` | Sessions login: cards inside a card, toggle overhang |
| `08-assistant-xxl.png` | Assistant at extra-extra-large: bar near the screen edges, coral spinner |
| `09-hosts-xxl.png` | Hosts at extra-extra-large: tab label cut to "Hos..." |
| `10-terminal-password-xxl.png` | Terminal password state: key bar and reply chips showing, address cut |
| `11-assistant-error.png` | Assistant error state: the same message twice |
