# 105. Describe the app once: the agent surface registry, the router and place cards

*Opened 2026-12-10, from the scope of item 103 and the owner's answers of the same day.*

**Model: Default (Opus 5.5). Lane AY. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 200, 95.**

## Who you are and what to read first

You are the builder of item 105 on the Kessik board. Read `docs/design/agent-places-and-settings-2026-12-10.md` in full, including "Answers, 2026-12-10" at its end. It is the design; this file names your part.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- No model ever approves a permission prompt. Every change the agent proposes needs the owner's tap. Class `deny` entries are never actionable.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

The owner wants the agent to reach every part of the app and propose a card for it ("turn on dark mode", "show me archived chats", "show me where the help section is", "change x task to opus", "change x task's thinking mode"), with no hand-kept list on the agent side: each feature describes itself once, where it is defined.

## What is fixed and what to do

Row K-A in section 8: the `AgentSurface` registry built from the existing enums through exhaustive switches (a new entry does not compile without its title, summary, parameters and class), the `surface-set` verb, the `AgentRouter` (including a `SettingsPage` path so Settings pages open from code), and the place card. Every place in section 4.1, the Security page as open only, "archived chats" mapped to Recently deleted. A test proves every enum case has an entry, and that a `deny` entry cannot route.

## Files it owns

Kessik/App/AgentSurface.swift, Kessik/App/AgentRouter.swift, Kessik/App/Shell.swift, Kessik/Features/Assistant/ChatDrawer.swift, Kessik/Features/Settings/SettingsView.swift, Kessik/Features/Assistant/AssistantView.swift, Kessik/Features/Assistant/AppCardView.swift, Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AssistantModels.swift, docs/agent-protocol.md, KessikTests/AgentSurfaceTests.swift, project.yml

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Take simulator screenshots of each new card and name them in the close-out. Append a `## Close-out, <date>` section to this file.

## Owner direction, 2026-12-10 (item 110)

The owner wants to ask in the chat for any place ("jobs", "shadow drafts") and have it either shown in the chat or opened. Item 110 moves the places into the drawer; this item makes them reachable from chat text. Where a place has a short list (jobs, drafts), prefer showing it as a card in the chat with an Open link.

## Note from the board session, 2026-12-10 (after item 110 landed)

Item 110 moved every place out of the Chat tab into the drawer, `Kessik/Features/Assistant/ChatDrawer.swift` (Kessik Home), with the places in `ShellPlace` in `Kessik/App/Shell.swift`. The registry describes those places and the drawer reads its rows from it where that is simple. `ChatDrawer.swift` is added to this item's files.
