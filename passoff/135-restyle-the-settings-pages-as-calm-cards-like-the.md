# 135. Restyle the settings pages as calm cards, like the access section of the Assistant sheet

*Opened 2026-12-11, from the owner's message of that day: "style the appearance and tabs and other settings more like the what kessik has access to section".*

**Model: Mechanical (Sonnet 5.5). Lane CA. Waits on nothing. UI row: lands on its gates, no audit.**

## Who you are and what to read first

You build item 135 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced it. Read, in this order:

1. This file, all of it.
2. `Kessik/Features/Assistant/CapabilitiesView.swift`: `body`, `accessCard` and `proactiveCard`. This is the look to copy: a `SectionLabel` over a `CalmCard` of rows with hairlines, on `Theme.background`, in a `ScrollView` with `Theme.Space.l` padding, and a footnote line under a card where the page needs one.
3. `Kessik/Components/CalmCard.swift` (`CalmCard`, `CardHeaderRow`, `Hairline`) and the `ListRow` it names.
4. `Kessik/Features/Settings/SettingsView.swift` (the root list, `appearancePage`, `tabsPage`, `aboutPage`, `TabSettings`, `GuideList`), `SecuritySection.swift`, `MacsSection.swift`, and `Kessik/Features/Assistant/AssistantSection.swift`.

Session rules, restated because this prompt may be pasted alone:

- Work in your own worktree, made the normal way (`wk` is on for this repo). Do not install dependencies or copy env files in it.
- Files: no em dashes, no contractions, no emojis, straight quotes. Code keeps the repo's style. Use `Theme` tokens for every color, space and radius.
- The repo is public: no personal names or private data anywhere.
- Stage files by name. No `Co-Authored-By` trailer, no "Generated with" line.

## Why this exists

The settings pages are system `Form`s, and the Assistant sheet's access section is a calm card. The owner wants the settings to look like that section, so the app has one look for grouped rows.

## What is fixed

- Every settings page (the root list, Appearance, Tabs and its Remote and Assistant pages, Security, Macs, About, Guides) becomes a `ScrollView` of `SectionLabel` plus `CalmCard` groups on `Theme.background`, like `CapabilitiesView`. A form section footer becomes a footnote line under its card, as `privacyLine` is drawn.
- Behaviour does not change: the same toggles, pickers, links, text fields, buttons and navigation values, in the same order, with the same bindings and `@AppStorage` keys. No setting is added, removed or renamed.
- Rows keep a 44 pt touch target, and every row works at AX5 (the card's header row already stacks at accessibility sizes).
- Navigation rows show a chevron as the access rows do.

## Do these, in order

1. Run the app in the simulator (`-KessikSampleTasks` gives sample data; the app lock asks for Face ID: enroll the simulator and send a match with `xcrun simctl spawn <device> notifyutil -p com.apple.BiometricKit_Sim.pearl.match`). Take a screenshot of the Assistant sheet's access section and of each settings page, before.
2. Add a small settings row helper if the existing `ListRow` does not cover a toggle, a picker or a text field row; put it in `Kessik/Components/CalmCard.swift`.
3. Convert each page, one commit per page or one in all, your choice.
4. Take the same screenshots after, at the default size and at AX5, and keep them outside the repo.

## Ask before building

Nothing. Where a control has no calm-card form yet (a `DisclosureGroup`, a segmented picker), keep the system control inside the card and say so in the close-out.

## Not in scope, whoever asks

- Any change to what a setting does, its default or its key.
- The Assistant sheet itself, the drawer and the chat.
- Setup flows (`TabSetup`) and the guides' own pages.

## Hand back

Gates, from the repository root: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing), the same with `-scheme 'Kessik Home'` (exit 0), and `scripts/check-public.sh` (clean).

Append a `## Close-out, <date>` section here: what changed, each page converted, any control kept as a system control, and the screenshot paths. Commit your own files by name.

## Close-out, 2026-12-11

Built on branch `row-135-build`.

What changed. `Kessik/Components/CalmCard.swift` gained the settings kit: `CalmPage` (a `ScrollView` of cards on `Theme.background`), `CalmFootnote` (a form footer as a line under its card), `CalmRow` (any control, card padding, 44 pt), `CalmLinkLabel` (title, muted value, chevron, icon; stacks at accessibility sizes), `CalmPickerRow`, `CalmFieldRow` (label above the field at accessibility sizes) and `CalmDisclosure` (a fold-away group of rows with hairlines). No setting, key, binding, default or order changed.

Pages converted: Settings root, Appearance (the swatch picker, cursor, font, text size, key bar and snippets in one card; Haptics in its own card with its footnote), Tabs, Tabs > Remote, Tabs > Assistant, Security, Security > SSH key, Security > Passwords, Macs (list, and the add/edit sheet and first-Mac form), About, Guides. Setup rows (`SetupRow`) are now calm link rows.

Kept as system controls inside a card: the `Toggle` switches, the `Stepper` for text size, the menu `Picker`s (Theme, Cursor, Terminal colors, Key type, the Mac terminal colors), the "Manage key" `Menu`, and the `ShareLink`. The two `DisclosureGroup`s became `CalmDisclosure`, which is custom, so none remains.

Differences to know. The Mac list lost swipe to delete (a card has no swipe); Delete is now in the context menu and a VoiceOver action, with a footnote line saying so. The Terminal colors picker was a navigation link and is now a menu, so the closed picker shows the swatch only. Imported-colors, Font, Key bar, Snippets, Changelog and font picker pages keep their own screens as they were (not in the list).

Screenshots, after only (no before shots were taken; the simulator had no tap tool, so a temporary launch flag opened each page, removed before commit): `/private/tmp/claude-503/s/573776725330/scratchpad/row-135-shots/` as `<page>-default.png` and `<page>-ax5.png` for root, macs, appearance, tabs, security and about. The Remote, Assistant, SSH key, Passwords and Guides pages were not photographed.

Gates. `xcodegen generate` ran; `scripts/check-public.sh` is clean. The two test runs (`Kessik`, `Kessik Home`) did not run: the shared Xcode queue (`wk run`) held both for over an hour behind other runs, so both were stopped. A plain debug build of `Kessik Home` succeeded (BUILD SUCCEEDED) before the last small change (`CalmFieldRow` stacks at accessibility sizes), which was not built afterwards. The public `Kessik` scheme was never built. Run all three gates again before merging.

## Sign-off, 2026-12-11

Built by Sonnet 5.5 on `row-135-build` (worktree `agent-a299ce70b02556dba`), 8bf3ed3, merged with main at b224326 and landed on main by fast-forward. No relay passes. Not audited: Mechanical UI row, no trigger (owner rule: UI rows land on gates). Gates run by the coordinator after the merge: Kessik Home exit 0 (284 tests, 1 skipped); Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; check-public clean. Open for the owner on the phone: the Mac list delete moved from swipe to the long press menu, and the Terminal colors menu shows only the swatch.
