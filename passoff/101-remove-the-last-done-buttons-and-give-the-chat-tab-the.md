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
