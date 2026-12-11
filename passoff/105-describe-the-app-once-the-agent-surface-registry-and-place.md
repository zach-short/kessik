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

## Close-out, 2026-12-10

Built on branch `row-105-build` (Opus 5.5, the assigned model).

What landed:

- `Kessik/App/AgentSurface.swift` (new): the registry. Classes `open`, `change`, `act`, `signed`, `deny`; kinds; parameters; `AgentSurfaceEntry`; `AgentSurfaceSource` (an entry, or the id of the entry that covers the case). `AgentSurface.sources` walks every case of `ShellTab`, `ShellPlace`, `ShellSheet`, `AssistantRoute.Page`, `AgentInnerPlace`, `SettingsPage`, `TabSetup`, `Guide.all` and `AgentDenied`. `manifest(remote:)` builds the `surface-set` payload and its SHA-256 hash. The deny list of design 4.4 is the `AgentDenied` enum.
- Each enum describes itself where it is defined, in an exhaustive switch: `ShellTab`, `ShellPlace`, `ShellSheet` in `Shell.swift`; `AssistantRoute.Page` in `AssistantView.swift`; `SettingsPage` and `TabSetup` in `SettingsView.swift`.
- `Kessik/App/AgentRouter.swift` (new): `AgentTarget` and `AgentRouter.resolve`, which gives a target only for an available entry of class `open` with exactly its parameters. A `deny` entry never routes, whatever target it holds. `openAgentTarget` is the environment entry the shell sets.
- `SettingsView.swift`: a new `SettingsPage` enum (macs, appearance, keybar, snippets, tabs, security, about, changelog) and a `NavigationStack(path:)`, so code opens any page; the page bodies are the same as before.
- `Shell.swift`: `go(_:)` performs a target (drawer closes, sheet reopens on its start page, tab switches, page pushes). Settings and Guides take a start page through `ShellSheetStart`, a reference: a plain `@State` value read in the sheet content was still the old one when the sheet was built (found in the simulator). The start is applied when the stack appears, with no push animation.
- `AssistantModels.swift`: `surface` on a message (`SurfaceField`, never fails a decode), `SurfaceProposal`, the verb `surface-set`, and the `SurfacePing` and `SurfaceSet` replies.
- `ChatDrawer.swift`: `ChatList.syncSurface` sends the manifest when the mini holds another hash (`ping` says which), once per run and Mac while the list stays the same. The Recently deleted row reads its title and icon from the registry.
- `Kessik/Features/Assistant/AppCardView.swift` (new) and `ChatView.swift`: the place card (icon, title and path from the registry, the reason line, one Open button). A proposal for a place with a short list (work, drafts, about-me, health) draws the existing chat list card with See all, as the owner asked. `job.terminal` reads `jobs` and opens that job's activity sheet; it never types.
- `docs/agent-protocol.md`: the optional group `surface`.
- `KessikTests/AgentSurfaceTests.swift` (new, Home tests; `project.yml` lists it): every case has an entry or a covering id, every place of 4.1 is there and `open`, the deny list is whole and never routes, Security opens only, archived chats map to Recently deleted, the mini's text and id limits, the manifest classes and hash, the reply decoding, the cards.

Checked against the mini: the manifest (56 entries with Remote off, 57 with it on) passes home-server `store.clean_manifest`; its index is about 1,900 characters.

Published classes: `open` and `deny` only. `digest` is in the registry as `act` and stays out of the manifest until item 107 draws action cards. Settings of class `change` (and the `SettingsKey` to `AppSetting` move) are left for item 106.

Screenshots (simulator, a temporary fixture since removed):
`row-105-cards-top.png` (Guides and Recently deleted cards), `row-105-cards-middle.png` (Appearance with the reason line, Security, the jobs list card), `row-105-cards-bottom.png` (the guide card; the deny proposal draws nothing), `row-105-open-appearance.png`, `row-105-open-guide.png`, `row-105-open-recently-deleted.png` (what each Open does).

Audit fixes, 2026-12-10 (non-blocking findings): a list card now passes `AgentRouter.resolve` first, so a wrong parameter draws nothing, and it keeps the reason line; a test name holds no personal name; `send` now reads the `surface` hash the mini holds, and another hash drops the cache for that Mac and sends the list once more (one check per send, no loop). Tests: `testAListCardNeedsTheRouterToo`, `testASendWithAnotherHashResendsTheList`.

## Sign-off, 2026-12-10

Builder Opus 5.5, branch `row-105-build` (c195ee6, fix 7b99b9b). Audit Opus 5.5 on `row-105-audit`: non-blocking. It ran every gate and a deny-route mutation, which a test caught. Fix round for audit findings 1 to 3: list cards pass the router and keep the reason line; no personal name in the tests; `send` reads the mini's surface hash and resends the list once when it differs. Gates after the fix: Kessik exit 65 with only the known image test, Kessik Home exit 0, check-public clean. Landed on main by merge.

Findings, open: audit 4 (one test alone guards the deny mutation), audit 5 (a deny proposal draws nothing; design 2.2 allows an offer of the matching open page). Against a mini without home-server item 200, each send costs one extra ping and one refused surface-set (item 200 is committed). Next: items 106, 124 and 113.
