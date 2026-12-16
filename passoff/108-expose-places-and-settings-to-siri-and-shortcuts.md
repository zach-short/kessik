# 108. Expose places and settings to Siri and Shortcuts

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-10, from the scope of item 103 and the owner's answers of the same day.*

**Model: Mechanical (Sonnet 5.5). Lane BB. Waits on 106.**

## Who you are and what to read first

You are the builder of item 108 on the Kessik board. Read `docs/design/agent-places-and-settings-2026-12-10.md` in full, including "Answers, 2026-12-10" at its end. It is the design; this file names your part.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- No model ever approves a permission prompt. Every change the agent proposes needs the owner's tap. Class `deny` entries are never actionable.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

The owner wants the agent to reach every part of the app and propose a card for it ("turn on dark mode", "show me archived chats", "show me where the help section is", "change x task to opus", "change x task's thinking mode"), with no hand-kept list on the agent side: each feature describes itself once, where it is defined.

## What is fixed and what to do

Row K-D in section 8 with answer 1: an App Intents adapter generated from the `AgentSurface` registry, for class `open` and `change` entries only; never `act`, `signed` or `deny`.

## Files it owns

Kessik/App/AgentIntents.swift, project.yml

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Take simulator screenshots of each new card and name them in the close-out. Append a `## Close-out, <date>` section to this file.

## Close-out, 2026-12-16

**Built.** `Kessik/App/AgentIntents.swift`: `AgentIntentCatalog` (pure mapping, `exposed = [.open, .change]` is the only class filter), `PlaceEntity` and `OpenPlaceIntent` (one Open action over every parameterless `open` entry, resolved again through `AgentRouter.resolve`), `SettingChoiceEntity` and `ChangeSettingIntent` (Home only, iOS 26, `UndoableIntent`; one choice per allowed value of each `change` entry), `KessikShortcuts` (Siri phrase "Open <place> in Kessik"). All values come from `AgentSurface.entries`, so a new entry appears with no second list. Entity synonyms carry the registry summary, so "archived chats" finds Recently deleted.

**Change path.** The intent asks the owner to confirm (`requestConfirmation`, "Theme: System > Light"), then runs `SettingCardView.makeActions` primary (same `AppSetting.write`), and registers the card's Undo with the system undo manager. A value already set returns "already" with no write.

**Reuse found.** AgentSurface, AgentRouter, AppSetting and SettingCardView.makeActions were all present (items 105 and 106) and are reused unchanged.

**Gap (needs a file this row does not own).** An Open intent leaves its target in `AgentIntentInbox.shared.pending`. Nothing consumes it until Shell.swift applies `.agentIntentRouting { go($0) }` (next to `.environment(\.openAgentTarget) { go($0) }`, Shell.swift:753). One line, owner of Shell.swift. Until then Open launches the app without navigating; Change works fully.

**Tests.** `KessikTests/AgentIntentsTests.swift` (12 tests; project.yml excludes in KessikTests, includes in KessikHomeTests). A first run caught a real bug: an `open` setting entry leaked into choices; choices now require `change`. Mutant (`exposed` plus `.act`) fails 3 assertions (3 failures, exit 65); restored.

**Gates, lane 2.** xcodegen ok; check-public clean; Kessik Home full suite exit 0, 627 tests, 1 skipped, 0 failures; `build -scheme Kessik` exit 0; git diff --check clean. Built KessikHome.app metadata lists ChangeSettingIntent, OpenPlaceIntent, PlaceEntity, SettingChoiceEntity and the auto shortcut.

**Not verified.** Context7 was not available to me; I checked the API against the iOS 27.3 SDK swiftinterface (AppIntent, AppEntity, EnumerableEntityQuery, UndoableIntent, requestConfirmation). Siri phrase matching, the confirm dialog and system Undo were not run on a device. The Shortcuts app opens in the simulator but only to its first-run page; I could not tap through to the action list (no UI automation), so there is no screenshot of Kessik's actions.

**Routing line (coordinator course correction).** Shell.swift now applies `.agentIntentRouting { go($0) }` (one line). The modifier applies a pending target on appear (`initial: true`), takes it once and clears it (`AgentIntentInbox.take()`, tested). The gap above is closed in code; not run on a device.

## Sign-off, 2026-12-16

Builder: Sonnet 5.5 (Mechanical, board tier), effort medium, branch row-108-build, a2ba8a0 plus the routing line fd2bb4a. Risk: standard (open and change only; a change uses the card's own action with the system confirmation and Undo). Review: builder evidence plus the coordinator's check; no independent auditor. test-weakening.py: <coordinator fills>. Not verified on a device: Siri phrase matching, the confirmation dialog, system Undo, the Shortcuts action list.
