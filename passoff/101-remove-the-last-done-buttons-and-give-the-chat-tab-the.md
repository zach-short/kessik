# 101. Remove the last Done buttons and give the Chat tab the shell top layer

*Opened 2026-12-10, from the item 84 close-out and the owner's feedback of the same day.*

**Model: Mechanical (Sonnet 5.5). Lane AU. Waits on 84.**

## Who you are and what to read first

You are the builder of item 101 on the Kessik board (`PASSOFF.md`). Read the item 84 file (`passoff/84-rebuild-the-shell-top-layer-sheets-and-tab.md`) in full, with its close-out: it built `.shellPagePushed(_:)`, the sheet detents and the drag indicator, and it lists the files below.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.

## Why this exists

The owner said on 2026-12-10: "the top content on every sheet is cut off. rather than a done button id prefer just a swipe down to close". Item 84 fixed the shell's own sheets. These files still put a Done button in a sheet, and the Chat tab still shows its own system navigation bar under the floating buttons.

## What is fixed

- Owner decision: no sheet has a Done or Close button. A sheet closes by the system swipe down, with `.presentationDragIndicator(.visible)`. VoiceOver keeps a close path (`accessibilityAction(.escape)` or the system sheet dismiss).
- A sheet that holds unsent input keeps `interactiveDismissDisabled` while the input is not empty, and asks before it discards it.
- A Select and Done pair that ends a selection mode (not a sheet) stays: `AssistantView.swift:92`, `JobsView.swift:63`, `DeletedChatsView.swift:59` (line numbers on 2026-12-10).
- A sheet must not set its own detents when the shell sets them, so `HealthSheet.swift` loses its own `.presentationDetents` (line 61 on 2026-12-10) and keeps the shell's 320 pt and large.

## Do these, in order

1. Remove the sheet Done buttons at (line numbers on 2026-12-10; check them):
   - `Kessik/Features/Assistant/HealthSheet.swift:54` (toolbar Done) and its detents at line 61
   - `Kessik/Features/Sessions/SessionsView.swift:450`
   - `Kessik/Features/Sessions/SessionsView.swift:72` (the tmux help sheet)
   - `Kessik/Features/Terminal/ScrollbackSearchSheet.swift:35`
   - `Kessik/Features/Agent/AgentSettingsView.swift:39`
   - `Kessik/Features/Agent/ClaudeCodeSettingsView.swift:52`
   - `Kessik/Features/Guides/Guides.swift:290`
   For each sheet that the shell does not present, add `.presentationDragIndicator(.visible)` where the sheet is presented.
2. In `Kessik/Features/Guides/Guides.swift`, also change the old text "Settings > Terminal > Haptics on key taps" (near line 183) to "Settings > Terminal > Haptics", because item 92 renamed the toggle.
3. `Kessik/Features/Assistant/AssistantView.swift`: hide its own navigation bar in the shell, move its pen (new chat) action into the shell's top bar as the item 84 close-out describes, and add `.shellPagePushed(!path.isEmpty)` to its `NavigationStack`, so the drawer edge swipe works on the Chat tab's root page and the swipe back works on a pushed page.
4. Tests in `KessikTests/EditionTests.swift` where a value can be tested (no Done in the listed sheets, the Chat tab reports a push).

## Not in scope, whoever asks

- Any change to `Shell.swift` or `PageHeader.swift` (item 84 owns them; if one is needed, say so in the report).
- Sessions in Kessik Home (item 95).

## Files it owns

Kessik/Features/Assistant/HealthSheet.swift, Kessik/Features/Sessions/SessionsView.swift, Kessik/Features/Terminal/ScrollbackSearchSheet.swift, Kessik/Features/Agent/AgentSettingsView.swift, Kessik/Features/Agent/ClaudeCodeSettingsView.swift, Kessik/Features/Guides/Guides.swift, Kessik/Features/Assistant/AssistantView.swift, KessikTests/EditionTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Append a `## Close-out, <date>` section to this file.

## Owner report, 2026-12-10

The owner saw this on a device build: on the Chat tab of Kessik Home, the system toolbar of `AssistantView` draws under the shell's floating buttons. The "Select" button (`AssistantView.swift` near line 92, `.topBarLeading`) shows behind the menu button, and the new-chat pen (near line 100, `.topBarTrailing`) shows behind the Macs and account capsule. Step 3 of this item fixes it. Both actions must stay reachable:
- The pen moves into the shell's top bar as item 84's close-out describes.
- "Select" (and its "Done" while selecting, and the bottom bar "Select all" and delete at line 108) stays reachable: put "Select" in the page itself (for example a text button on the "Recent chats" header row), not in the hidden navigation bar. While selecting, the bottom bar may stay a system toolbar.
- Take a screenshot of the Chat tab top on iOS 26 (Kessik Home, the assistant on) and confirm nothing draws under the floating buttons.

Because this is now a visible defect on the owner's phone, build this item on its board tier (Sonnet 5.5), not the trial tier.

## Close-out, 2026-12-10

Built on Sonnet 5.5 (the board tier) on branch `row-101-build`.

What changed:
- `AssistantView.swift`: the system navigation bar is hidden (`.toolbar(.hidden, for: .navigationBar)`), so nothing draws under the shell's floating buttons. The title row ("Assistant", or "Select chats" and the count while selecting) is the first list row. The new-chat pen is on that row. `Shell.swift` has no top bar hook for a page action, so the pen stays in the page header next to the title, as the brief allows. "Select" sits on the "Recent chats" header row; while selecting, "Done" is on the title row. The bottom bar "Select all" and "Delete" stay a system toolbar. `.shellPagePushed(!path.isEmpty)` is on the list inside the stack. A `contentMargins(.top, 52)` holds the room under the floating buttons: with the bar hidden, the list did not start below the shell's safe area bar on the iOS 27.2 simulator (the title sat behind the menu button until the margin was added). If the shell's inset does reach the list on the iOS 17 and 18 path, that margin may double the gap there; not seen.
- Done buttons removed: `HealthSheet` (and its own detents), the archived sessions sheet, `ScrollbackSearchSheet`, `AgentSettingsView`, `ClaudeCodeSettingsView`, `GuideSheet`. The tmux help sheet in `SessionsView` was a `SheetScaffold` whose primary action was "Done"; `SheetScaffold` is not owned here, so it is now a plain title, text and command view with medium and large detents. All of these show `.presentationDragIndicator(.visible)`.
- `Guides.swift`: "Haptics on key taps" is now "Haptics".
- `EditionTests.swift`: `testGuidesUseTheCurrentHapticsLabel`. The Chat tab push report is covered by the existing `testOnlyTabsThatPushNeedAPushReport`.

Gates: Kessik exit 65, Executed 482 tests, 1 failure (ImageUploadTests.testOtherImagesBecomeJPEG). Kessik Home exit 0, Executed 163 tests, 1 skipped, 0 failures. check-public clean.

Screenshot: `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-101-chat-top.png` (Kessik Home, assistant on, iOS 27.2 simulator).

Not seen: the selecting state (no Mac, so no chats, so Select is not drawn), any sheet in the simulator, AX5, light mode, VoiceOver, iOS 17 and 18.

## Sign-off, 2026-12-10

Landed on its gates with no auditor: the board session read the diff summary and looked at `row-101-chat-top.png` (nothing under the floating buttons). Owed: the `.contentMargins(.top, 52)` in `AssistantView.swift` is a stopgap, because with the navigation bar hidden the list does not start below the shell top layer; the real fix is in `Shell.swift` (`ShellTopLayer`), and on iOS 17 and 18 the margin may double the gap. The selecting state and the sheets that lost their Done buttons were not seen in the simulator.
