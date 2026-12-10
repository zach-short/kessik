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
