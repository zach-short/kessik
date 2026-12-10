# 106. Change a setting by card, with Undo

*Opened 2026-12-10, from the scope of item 103 and the owner's answers of the same day.*

**Model: Mechanical (Sonnet 5.5). Lane AZ. Waits on 105.**

## Who you are and what to read first

You are the builder of item 106 on the Kessik board. Read `docs/design/agent-places-and-settings-2026-12-10.md` in full, including "Answers, 2026-12-10" at its end. It is the design; this file names your part.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- No model ever approves a permission prompt. Every change the agent proposes needs the owner's tap. Class `deny` entries are never actionable.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

The owner wants the agent to reach every part of the app and propose a card for it ("turn on dark mode", "show me archived chats", "show me where the help section is", "change x task to opus", "change x task's thinking mode"), with no hand-kept list on the agent side: each feature describes itself once, where it is defined.

## What is fixed and what to do

Row K-B in section 8: the settings card on item 98's action bar, showing the old and the new value and the reason line, changing the setting only on the owner's tap, with Undo in the done state. The settings in section 4.2, including Appearance (dark, light, system) and the Remote tab switch; the Assistant switch stays deny. A tainted topic's message shows no settings card.

## Files it owns

Kessik/Features/Assistant/AppCardView.swift, Kessik/Features/Assistant/ChatCardView.swift, KessikTests/AgentSurfaceTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Take simulator screenshots of each new card and name them in the close-out. Append a `## Close-out, <date>` section to this file.
