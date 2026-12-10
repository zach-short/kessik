# 95. Make Kessik Home chat-first: sessions one level down, a job's terminal from its detail, and the agent activity view

*Opened 2026-12-10, from the owner's decision and its revision of the same day, recorded in section 1 of `docs/design/reference-observation-2026-12-10.md`.*

**Model: Default (Opus 5.5). Lane AS. Waits on 84, 89, 78.**

## Who you are and what to read first

You are the builder of item 95 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/reference-observation-2026-12-10.md`: section 1 (Kessik Home is chat-first, revised 2026-12-10) and the sections named in "Why this exists".
3. The files in "Files it owns" below, and the close-outs of the items in "Waits on".
4. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask the owner first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command the owner runs; print it.
- The `agent` user never gets access to the owner's home folder or the owner's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

The owner decided on 2026-12-10 that Kessik Home is a clean chat with the home agent. The home agent has the agency: it runs tasks, uses the browser, coordinates other agents and makes tasks, and the phone shows a clean chat of what it does and what it reports: what it is doing, its steps, its questions and its results. The owner revised the decision the same day: sessions and terminals stay in Kessik Home, but as a second-class place. The owner reaches a job's session from inside the job, through a quiet "Open the terminal" link in its detail under the agent's steps, and all sessions one level down. The public edition keeps Sessions as a tab. This row makes Home chat-first and gives the job and task views one "agent activity" form.

## What is fixed

Read these before changing anything. Do not relitigate them.

- The safety rules do not change. The agent never approves a permission prompt. It sends nothing and spends nothing without the owner's tap. A job still starts only from the signed tap on its card or the task sheet.
- Out of Kessik Home's always-visible chrome, behind `#if KESSIK_HOME` as the code already does: the round Sessions button beside the tab bar, and the Macs button in the top right capsule. Find each by name in `Shell.swift`; the line numbers on `main` will have moved.
- One level down in Kessik Home: a "Sessions" place in the drawer, under the divider beside Remote (it replaces the "Archived sessions" place, because the Sessions sheet holds Archived inside it). It opens today's Sessions sheet (items 62 and 88) with all its parts, including New session, Computers and Add a Mac. **Owner's call H** (design section 7) can move it to Settings instead; the recommendation is the drawer.
- A job's terminal from its detail: the agent activity view shows a quiet text link "Open the terminal" (`.appFootnote`, `Theme.textSecondary`, a `terminal` glyph, no capsule, no accent) under the steps, only when the job has a session. It opens the existing terminal cover (`TerminalScreen(link:command:title:tmuxName:)`, which `ChatView.swift` and `JobsView.swift` already present); reuse that path, do not build a new one.
- The job card in the chat keeps no terminal button: "Open terminal" (`HandoffCardView.swift`, the `onOpen` button) moves off the card into the job's detail as the link above.
- The public edition is unchanged: Sessions is a tab, and terminals, Remote, the Claude Code chat (items 75 and 76) and Archived sessions stay where they are.
- The agent activity view (`AgentActivityView`, new) is the one form for a job or task in Home. From the top: one state line (the state word and how long ago, for example "Working, started 4 min ago", "Needs input", "Done 2 min ago", "Could not finish"); the current step as the activity label of home-server item 184 with its icon; the steps (from the detail verb of home-server item 183 when it exists, else from the job events) with a check for each done step and a small spinner for the running one; the quiet "Open the terminal" link; the updates, one line each with a time; the open question, if any, with its reply field or question card; and the result (the summary, and the outputs as rows that open in Work). A running job's actions are Reply and Stop; a finished job's are the ones item 44 gives (Review, Push, Undo), each still a signed tap where its level needs one.
- The job card in the chat (`HandoffCardView`, item 89) shows the compact form: the state line and the current step, and a tap opens the task sheet of item 72 (or the thread of item 93 once it lands).
- States are read, never guessed: a missing field leaves its line out. The view draws with `Theme` tokens, `Theme.Motion.standard` for a new step, `.contentTransition(.numericText())` for times, and `.sensoryFeedback(.warning, ...)` once when the state turns to "Needs input" while the view is open.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/AgentActivityView.swift` (new)
- `Kessik/App/Shell.swift` (Home chrome and the drawer place only)
- `Kessik/Features/Assistant/HandoffCardView.swift` (move "Open terminal" off the card, use the compact activity form)
- `project.yml` (the new test file in the two test lists, nothing else)
- `KessikTests/EditionTests.swift`
- `KessikTests/AgentActivityTests.swift` (new)

Overlaps: `Shell.swift` with rows 73, 84, 96 and 97; `HandoffCardView.swift` with rows 12 and 89; `EditionTests.swift` with rows 84 and 96; `project.yml` with many rows. If reaching the existing terminal cover from the activity view needs a one-line change in `ChatView.swift` or `JobsView.swift`, it is allowed only when no row naming that file is `IN FLIGHT`, and it is named in the close-out. Do not start while any of the owned files is named by an `IN FLIGHT` row.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. Confirm items 78, 84 and 89 are `DONE` or `COMMITTED`; if not, stop.
2. Ask the owner call H if it is not answered in this file or on the board.
3. List every always-visible Home entry point into sessions with a `grep` for `sessionsSheet`, `SessionsSheet`, `ShellPlace`, `macs` and `archived` in `Shell.swift`, and write the list in the close-out before you change anything.
4. Remove the round Sessions button and the top Macs button from Kessik Home, and add the Sessions place to the Home drawer.
5. Build `AgentActivityView` with the quiet terminal link and its compact form, and use the compact form in `HandoffCardView`.
6. Tests in `EditionTests`: the Home shell has no round Sessions button and no Macs button, and has a Sessions drawer place that opens the Sessions sheet; the public shell still has the Sessions tab. Tests in `AgentActivityTests`: each state draws its line; a missing field draws nothing; the terminal link shows only when the job has a session; no action in the view starts, approves or pushes a job except the signed buttons.
7. Run both editions in the simulator: in Home, open a job's terminal from its detail and the Sessions sheet from the drawer; in the public edition, check that Sessions, terminals and the Claude Code chat still work.

## Ask before building

**Owner's call H**: all sessions one level down in the drawer (recommended) or in Settings.

## Not in scope, whoever asks

- Any change to the public edition's sessions, terminals or Claude Code chat.
- The Sessions sheet's own content (items 62 and 88).
- The task sheet (item 72), the thread (item 93), and the detail verb on the mini.
- Deleting any Swift file.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild build -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```

Green means: the test run exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, the Home build exits 0, and `check-public.sh` is clean. One xcodebuild at a time on this Mac: wait with `until ! pgrep -x xcodebuild >/dev/null; do sleep 20; done`.

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size), with Reduce Motion off and on, in dark and light mode, of every screen you changed, and name them in the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the item 84 audit, 2026-12-10

The Opus audit of item 84 left two findings in `Shell.swift`, which this item owns next:
- N1: `.accessibilityAction(.escape, close)` sits on the content of every shell sheet (`Shell.swift` near line 940), including sheets that push pages (Settings, Guides, Capabilities). On a pushed page a VoiceOver escape may close the whole sheet instead of going back. Fix: remove it and rely on the system escape, or add it only to sheet roots that do not push. Check with VoiceOver on a pushed Settings page.
- N2: the Work tab reports a push through `onAppear`/`onDisappear` of the `JobsView` root (near lines 630-631). A full-screen cover can fire `onDisappear`. Fix: give the Work stack a `NavigationStack(path:)` with a path the shell owns and set `.shellPagePushed(!path.isEmpty)`.

## Close-out, 2026-12-10

Built on Sonnet 5.5 as a tier trial (the owner approved it with a fuller brief), on branch `row-95-build`. An Opus audit follows. Owner's call H was answered: the Sessions place is in the drawer.

Step 3, the entry points into sessions before the change (grep of `Shell.swift`): the round Sessions button in `bottomBar` (`ShellChrome.sessionsButton`, route `ShellRoute.sessionsButton` = `.sessionsSheet`); the Macs button in `topBar` (`ShellChrome.macsButton`, route `.macsButton` = `.sessionsSheet`, drawn by `route(_:)`); the `ShellPlace.archived` drawer place (`ShellDestination.of(.sessions)`); `ShellRoute.sessionsSheet.opens` = `.sessions`; the `ShellMacsMenu` "Sessions" row (`onShowSessions`, not drawn today); the Connection sheet's "Open Sessions" when the Mac has a problem; `AppTab.sessions` links (`showTab`).

What changed:

- `Shell.swift`: `ShellChrome.sessionsButton` and `macsButton` are false in Kessik Home. The Home drawer place `archived` is now `sessions` ("Sessions", glyph `terminal`), routed to the Sessions sheet, always shown (also with the assistant off). The public edition keeps `macs`, `archived`, `guides` and its Sessions tab.
- Audit N1: `.accessibilityAction(.escape, close)` is removed from every shell sheet; the system escape of a swipe-closable sheet is used. Not checked with VoiceOver.
- Audit N2: the Work tab has a `NavigationStack(path:)` with a path the shell owns (`workPath`), and `JobsView` carries `.shellPagePushed(!workPath.isEmpty)`. The onAppear and onDisappear report is gone.
- From item 100: on iOS 26 the chat box leaves `tabViewBottomAccessory`. Each tab's page has it in a bottom `safeAreaInset` (shown when `showsComposer && !typing`), so it has no system glass and the tab bar never shows through it. `composerBox` has a new `atRest` flag: a tap on the box at rest starts typing mode, as the accessory box did. The 110 pt offset of `composerNotice` is unchanged and not checked. `ComposerAccessory` is left in the file (now unused) and `PillComposer`'s `inAccessory` input can go later, in `PillComposer.swift`, which this row does not own.
- New `AgentActivityView.swift`: `AgentActivity` (plain value from a `Card` or a `Job`: status, last event as the current step, update time, repo, session) and the view in a full and a compact form. The state line is the `JobLook` word plus "N min ago" when the time is known. A missing field draws nothing. The "Open the terminal" link (`.appFootnote`, `Theme.textSecondary`, `terminal` glyph) shows only in the full form and only with a session, and calls the `onOpenTerminal` closure. `.sensoryFeedback(.warning)` fires when the state turns to "Needs you". No other control exists.
- `HandoffCardView.swift`: the status row is the compact form; the "Open terminal" button is gone. "Answer" stays.
- Tests: `EditionTests` (Home: no Sessions or Macs button, a Sessions drawer place routed to the Sessions sheet; public: the Sessions tab stays; old expectations changed from `archived` to `sessions`) and new `AgentActivityTests` (6 tests). `project.yml` lists the new file in the `KessikTests` excludes and the `KessikHomeTests` includes.

Gates: `xcodegen generate` ok. `xcodebuild test -scheme Kessik`: exit 65, Executed 474 tests, with 1 failure (ImageUploadTests.testOtherImagesBecomeJPEG, the known one); KessikHomeTests Executed 160 tests, with 1 test skipped and 0 failures. `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 160 tests, with 1 test skipped and 0 failures. `scripts/check-public.sh`: clean (personal word list absent in a worktree).

Screenshots (default size, dark, iPhone 17, iOS 27.2 simulator), in `/private/tmp/claude-503/s/573776725330/scratchpad/shots/`: `row-95-home-default.png` (no Sessions button, no Macs button), `row-95-drawer.png` (Sessions place), `row-95-sessions-sheet.png` (the Sessions sheet from the drawer).

Not seen: AX5, light mode, Reduce Motion, VoiceOver; the job card and the activity view (no Mac, so no job data; the full form has no caller yet); the public edition in the simulator. A first drawer screenshot was a corrupt frame and was discarded.

Owed:

- Wiring the terminal link: the full form has no caller. The caller (`ChatView.swift` `open(job:)` or `JobsView.swift` line 141, both own a `SessionLaunch` and the `TerminalScreen` cover) passes the closure. The task sheet (item 72) or the thread (item 93) places the full form.
- N2 caveat: `JobsView` opens its Archived list with a destination-based `NavigationLink`, which a `NavigationStack(path:)` path does not record. The path is empty on that page, so the drawer's edge swipe may be on there. The fix is a `navigationDestination(for:)` link in `JobsView.swift`, not owned here.
- The failed state reads "Could not start" (item 89 copy), not the brief's example "Could not finish".
- The steps, updates, question and result parts of the full form are not built: the model types have no such fields (row 56 owns `AssistantModels.swift`).
- Remove `ComposerAccessory` and `PillComposer`'s `inAccessory` input later.

## Audit and fix round, 2026-12-10

Opus 5.5 audit: blocking (F1). Built on Sonnet 5.5 as a tier trial; the fix round ran on Opus 5.5 in the board session.

- F1 (blocking, fixed): the Work tab path did not record the "Archived jobs" push, because `JobsView` used a destination link; the drawer edge swipe then took the back swipe on that page. `JobsView.swift` now opens Archived jobs with `NavigationLink(value: ArchivedJobsRoute())` and registers the destination on the root list only. This is the one-line `JobsView.swift` change the item allows (no row naming that file was in flight).
- F2 (fixed): the close-out said the iOS 26 composer code did not run in the simulator. It did: `usesSystemTabBar` is only `#available(iOS 26.0, *)`. The audit took the screenshots `row-95-audit-composer-rest.png`, `-typing.png` and `-typing-nokeyboard.png`: at rest the box has Kessik's own surface over the system tab bar, and with the on-screen keyboard the box rides above it. The test count is 6.
- F3 (owed, older than this item): with a hardware keyboard, the typing box sits on the system tab bar and the tab icons show through it (`bottomLayer` in `Shell.swift`). Fix: pad the typing box above the tab bar while `typing && !keyboardShown`. Owed to the next row that owns `Shell.swift`.
- F4 (fixed): the composer notice drew twice while typing; the overlay now shows only when not typing.
- F5 (fixed): the test that claimed the view starts nothing is renamed to what it proves: drawing the view calls nothing.
- F6 (owed, nits): `ComposerAccessory` and the `close` parameter of `ShellSheetPresentation` are unused; `HStack(spacing: 6)` in `AgentActivityView.swift` is a literal; an `ISO8601DateFormatter` is made on each redraw.
