# 60. Move the app to the new shell in both editions

*Opened 2026-12-10, from design row D2 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5). Lane T. Waits on 59.**

## Who you are and what to read first

You are the builder of item 60 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.1 (the shell and both option tables), section 5.5, section 9, and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/App/RootView.swift` (the `Edition` enum, `AppTab`, the tab shell) and `Kessik/App/KessikApp.swift`.
4. `scripts/check-public.sh` (the public check) and `project.yml` (the public target excludes `Features/Assistant`).
5. The close-out of item 59 (which API route it took for the pill bar and the round Sessions button).
6. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

This item puts the new chrome (item 59) in charge of the app. Kessik Home gets three tabs (Chat, Tasks, Work) in a floating pill bar, a round Sessions button, round top buttons and a drawer. The public edition gets the same chrome with its own tabs. Until now the app is a system tab view with Sessions, Remote, Assistant and Settings.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Answer 1: Kessik Home gets three tabs (Chat, Tasks, Work) in a floating pill bar, a round Sessions button, round top buttons with the channel pill, and a drawer; Remote moves to the drawer and the Sessions sheet; Settings moves to the avatar button.
- Top buttons (section 5.1): left, the drawer button. Middle, in Everything: a status button, the Kessik mark tinted by the one shared connection state (`Kessik/App/ConnectionState.swift`, item 15). Right: a capsule with the Macs button (opens the Computers part of the Sessions sheet) and the avatar (Settings).
- Public edition (section 5.1, option (a)): the same chrome with a pill bar of Sessions and Remote (Remote only when Settings turns it on). Round top buttons: drawer (Macs, Archived sessions, Guides), status, avatar. No round Sessions button, because Sessions is a tab. Answer 6 later gave the public edition a Chat when an agent is plugged in; item 75 adds that tab. This item builds the public shell without Chat.
- Tasks and Work do not exist yet (items 66 and 67). Work hosts today's `JobsView` until item 67 replaces it. Tasks shows a `CalmState` that says what arrives and shows no fake data until item 66 replaces it. The Sessions button opens today's Sessions screen as a sheet until item 62 replaces it. The Macs button opens today's Mac menu until item 62. The middle status button opens the connection detail that the shared status already shows, until item 71 routes it to the capabilities page. Put those four routes behind one small `ShellRoute` type in `Shell.swift` so later rows change one line each.
- The drawer (item 59) shows, until item 63 fills the Channels section: the places that are not tabs (Remote, Drafts, About me, Health, Archived sessions) in Kessik Home, and Macs, Archived sessions and Guides in the public edition.
- `KessikApp.swift` is also owned by row 40 (OPEN). The two never run at the same time.
- Edition split is compile time: `KESSIK_HOME` (`Config/Home.xcconfig`). Public code must not reference `Features/Assistant`. `scripts/check-public.sh` must still pass.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/App/RootView.swift`
- `Kessik/App/KessikApp.swift`
- `Kessik/App/Shell.swift`
- `KessikTests/EditionTests.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read `RootView.swift` and `KessikApp.swift` fully, and the close-out of item 59.
3. Create `Kessik/App/Shell.swift`: the shell view, its tab enum per edition, and `ShellRoute` (the four routes in "What is fixed"). Compile the Home tabs under `#if KESSIK_HOME` the way `AppTab` does today.
4. Rebuild the Kessik Home layout with `PillTabBar`, the round Sessions button, the top buttons and the `Drawer`. The Chat tab hosts today's `AssistantView`. Keep the Settings gate that turns the Assistant on or off.
5. Rebuild the public layout with the same parts and its two tabs. Check the public target compiles without the Assistant folder.
6. Move Remote and Settings to their new places: Remote in the drawer and in the Sessions sheet header (a button), Settings at the avatar. Every old route still works (deep links and the Settings gate).
7. Update `EditionTests.swift`: the Home tabs, the public tabs, Remote shown only when on, and the Assistant absent from the public enum. Keep `EditionTests.swift` in the `KessikHomeTests` includes (it already is).
8. Run `scripts/check-public.sh` and the Kessik gate. Take screenshots of both editions at the default size and AX5.

## Ask before building

**Owner's call:** In the public edition, answer 6 adds a Chat when an agent is plugged in. Should that Chat be a third tab in the pill bar (Chat, Sessions, Remote), or a screen opened from the drawer? Recommendation: a tab, shown only while an agent is connected and passes its capability check, so a fresh install looks as it does now. This item builds the shell without it and item 75 decides the tab with Zach's answer. Either answer may be no. Nothing in this item waits on it.

## Not in scope, whoever asks

- Channels and their data (item 63), the Sessions sheet (item 62), Tasks (item 66), Work (item 67), the capabilities page (item 71).
- Any change to `OnboardingFlow.swift` (row 26 owns it), `project.yml`, or the notify rule, Live Activity and deep links (row 40).
- The public-edition Chat (items 74 to 76).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. Also run `scripts/check-public.sh` and make sure it passes, and make sure both the Kessik and KessikHome schemes build. The design's gate: Kessik gate; both editions build; the public check script passes. Zach checks both editions in the simulator.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Owner's call answered, 2026-12-10

Zach: in the public edition, Chat is a tab (tabs: Chat, Sessions, Remote), with the same look as Kessik Home. A user with no agent connected sees a short setup card in Chat.

## Close-out, 2026-12-10

Done on 2026-12-10 by Default (Opus 5.5) on branch `row-60-build`. Not merged and not pushed; the board runner lands it.

**What changed and why.**

- `Kessik/App/Shell.swift` (new): the floating shell for both editions, built from the item 59 parts. It does not use the system tab bar (the overlay route of item 59). It holds:
  - `ShellTab`: Chat, Tasks and Work in Kessik Home; Chat, Sessions and Remote in Kessik (the owner's call answered on 2026-12-10). Remote is a public tab only while Settings turns it on. `ShellTab.start` is Chat in Kessik Home and Sessions in Kessik, so a fresh public install opens on the screen it opened on before.
  - `ShellPlace`: the drawer places. Kessik Home: Remote (only when on), Drafts, About me, Health (only while the assistant is on), Archived sessions. Kessik: Macs, Archived sessions, Guides.
  - `ShellRoute`: one line each for the parts that later rows replace. Work is today's `JobsView` (item 67), Tasks is one `CalmState` sentence with no fake data (item 66), the round Sessions button opens today's Sessions screen as a sheet (item 62), the Macs button opens today's Mac menu (item 62), the status button opens the connection detail (item 71).
  - `ShellDestination`: maps every old link (`showTab` from Guides, Remote and the Assistant) and every drawer place to a tab or a sheet.
  - `ShellStatusTone`: the status button tint from the one shared `ConnectionStatus` (online, waits for you, offline).
  - The layout: the top bar (drawer button, the Kessik mark with a ring in the status tint, and a capsule with the Macs menu and the avatar in Kessik Home, the avatar only in Kessik) sits above the pages, not over them, so each page keeps its own header. The pill bar floats at the bottom through `safeAreaInset`, with the round Sessions button at its trailing side in Kessik Home only. Tabs opened once stay alive, so a tab keeps its navigation when the user comes back.
  - Sheets: Sessions (with a Remote button in its header while Remote is on), Settings (the avatar), Remote, Connection, Macs, Guides, Use another Mac, and in Kessik Home Drafts, About me and Health. A sheet asked for while another is open opens after the first one closes.
  - The public Chat tab is a short setup card: no agent is connected, and Chat works with an agent on the user's own Mac. Item 75 replaces it.
  - The Settings gate stays: in Kessik Home, with the assistant switch off, Chat, Tasks and Work each say so and link to Settings, and the assistant drawer places hide.
- `Kessik/App/RootView.swift`: `RootView` now hosts `Shell` and keeps only the liveness checks that feed the shared connection status. `AppTab` stays as the list of places an old link can open, so Guides, Remote and the Assistant work without a change. `AppTab.visible` stays only because `AssistantTests.swift` and `RemoteTests.swift` (outside this item) still call it.
- `Kessik/App/KessikApp.swift`: one comment (onboarding ends on the start tab of the shell).
- `KessikTests/EditionTests.swift`: the tabs of each edition and the start tab; Remote shown only when on (tab in Kessik, drawer place in Kessik Home); the assistant absent from every public enum; the assistant switch hides its drawer places; every old route lands on its place; the `ShellRoute` lines; the status tone for each connection status.

**Item 59 findings.** Finding 3 is fixed: the top bar and the bottom bar each sit in a `GlassEffectContainer` on iOS 26 (checked in the iPhoneSimulator 27.2 SDK `SwiftUICore.swiftinterface`; Context7 was not present in this session). Finding 8 is handled for the shell only: the pill bar and the Sessions button step aside while the keyboard is up, so a page's own text field sits on the keyboard with nothing between. The `PillComposer` is not placed yet, because the Chat page (`ChatView.swift`) is not a file of this item; its focus binding goes with the row that rebuilds the Chat page (item 64 or 68).

**Gates.** `xcodebuild test -scheme Kessik` on iPhone 17: exit 65, KessikTests "Executed 317 tests, with 1 failure", the one failure `ImageUploadTests.testOtherImagesBecomeJPEG`; KessikHomeTests "Executed 115 tests, with 1 test skipped and 0 failures". `xcodebuild build -scheme 'Kessik Home'`: exit 0. `scripts/check-public.sh`: exit 0, clean; the personal words half was skipped because no `Config/personal-words.txt` exists in this checkout or the main one.

**Screenshots.** On a scratch simulator (iPhone 17, iOS 27.2): the Kessik Home Chat tab at the default size and at AX5, the Kessik Home Chat tab with the assistant switch off, and the public Sessions tab at the default size and at AX5. The drawer, the sheets and the public Chat card need a tap, and the simulator control tool had no access to the device in this session, so those were not taken.

**Still owed.**

- Screenshots of the drawer, the sheets and the public Chat card, at the default size and at AX5, for Zach's check.
- Delete `AppTab.visible` together with the two old assertions in `AssistantTests.swift` and `RemoteTests.swift` (files outside this item).
- The Archived sessions place opens the Sessions screen, because the archived list is private to `SessionsView` until item 62.
- The public Guides list passes `from: .remote` to `GuideView` so that both "Open" buttons show; a neutral source value would need a change in `Guides.swift`.
- At AX5 the Chat page scrolls under the floating pill bar, as the design intends; the last row scrolls clear of it.

**Audit fix round 1, 2026-12-10.** The audit found 1 blocking and 9 non-blocking findings.

- Finding 1 (blocking), fixed: Kessik Home opens on Chat, so nothing logged in to the saved Mac until the Sessions sheet opened. `RootView` now calls `link.connectSavedOnce()` on appear and when the app becomes active, when a Mac is set. The call on the Sessions page is harmless, because `connectSavedOnce` runs only once. No test: the call needs a live `MacLink` with saved credentials, and the test bundles have no seam for that.
- Finding 2, fixed: the Sessions button, the Macs button and the status button now go through their `ShellRoute` lines (`perform(_:)` for a sheet, `route(_:)` for the menu). `ShellRoute.opens` names the sheet a route opens, and the test checks it.
- Finding 3, fixed: the Kessik Home routes and the Tasks sentence compile only under `KESSIK_HOME`.
- Finding 5, fixed: VoiceOver reads the top bar as menu, Connection, Macs, Settings (sort priorities in one container).
- Finding 6, fixed: Done and the Remote header button carry the 44 pt minimum on their labels.
- Finding 10, fixed: with Reduce Motion the drawer fades in place and uses a plain ease animation (`Drawer.swift`, this change only).
- Open, in files outside this item: (4) the old `.toolbar(.hidden, for: .tabBar)` calls (`ChatView.swift:45`, `DeletedChatsView.swift:78`, `JobsView.swift:83`, `AssistantView.swift:91`) no longer hide the pill bar in a chat thread or in select mode, so two bars stack; (7) strings that name the old tabs (`AssistantView.swift:155`, `SecuritySection.swift:171`, `AssistantSection.swift:14`); (8) with the assistant off, all three Home tabs say "The assistant is off"; (9) `ShellMacsMenu` copies `MacMenu.swift` until item 62 replaces both.

Gate after the fixes: `xcodebuild test -scheme Kessik`, exit 65, KessikTests "Executed 317 tests, with 1 failure" (only `ImageUploadTests.testOtherImagesBecomeJPEG`), KessikHomeTests "Executed 115 tests, with 1 test skipped and 0 failures"; `xcodebuild build -scheme 'Kessik Home'`, exit 0; `scripts/check-public.sh`, exit 0.

Sign-off, 2026-12-10: builder Opus 5.5, auditors Opus 5.5 (two separate worktrees), branch row-60-build, relay passes 0, fix rounds 1 (saved Mac not connected at launch, blocking, fixed). Fixed after audit 2: connect after a Mac switch (N1). Drawer.swift edit allowed by the board runner for Reduce Motion only. Open: 4 old tab-bar hide calls let two bars stack in a chat thread and select mode; 7 strings that name the old tabs; 8 all three Home tabs say the assistant is off when it is off; 9 ShellMacsMenu copies MacMenu.swift; N3 the route() fallback label is always Macs, item 62 sets it; screenshots of the drawer, the sheets and the public Chat card not taken (all open).
