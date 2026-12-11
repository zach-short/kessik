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
