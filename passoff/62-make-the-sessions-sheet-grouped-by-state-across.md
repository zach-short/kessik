# 62. Make the Sessions sheet grouped by state across all saved Macs, with Earlier, Computers, Check again and Add a Mac

*Opened 2026-12-10, from design row D4 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane U. Waits on 60, 61.**

## Who you are and what to read first

You are the builder of item 62 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.6 (the Sessions sheet), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Features/Sessions/SessionsView.swift` (the list today), `MacMenu.swift`, and the close-out of item 61 (the state model).
4. `Kessik/Features/Onboarding/OnboardingFlow.swift`, `TailscaleSetup.swift` and `Kessik/Components/StepFlow.swift` (the step flow Add a Mac reuses; read only).
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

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

The sessions list shows one Mac and no state. Zach has two Macs and wants one list: what needs him, what works, what waits for his turn, and which Macs answer. Kessik's strength over a cloud agent is that every tmux session on every Mac shows, reached directly over SSH and Tailscale with no desktop app running.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.6 is the spec. Header: title, close at the left, refresh at the right, one status sentence under the title ("6 sessions on 2 Macs. 1 needs you."). A pill button "New session" opens the folder picker with a Mac choice when more than one Mac is saved.
- Groups in this order: Needs input, Working (a small spinner in the accent), Your turn (a "Ready for review" capsule when a job ended with a passing gate and commits), Shells (tmux sessions that are not Claude), Earlier (archived sessions, and sessions on a Mac that does not answer, marked "Mac not reachable"; a tap on an archived one restores it as today).
- Each row: an icon well, the title (the session name, or the job's repo and task line for a job), and a muted line such as "Stopped 7 min ago · mini". The Mac name is the short name Zach gave it, never an address.
- Computers: one row per saved Mac with the name, "Checked 2 min ago", and one state line: "Reachable", "Asleep or off the network", or "Tailscale is off on this phone". Under the card: "Checked just now · Check again". A tap opens Edit Mac. Then a Remote row (the trackpad for the active Mac).
- Add a Mac: a pill button that opens the existing step flow: "Do this at the Mac you want to add", turn on Remote Login, join Tailscale, then "Look for my Mac", which scans the tailnet and the local network as Edit Mac does today. No desktop app is needed on the Mac. Reuse the step flow without changing `OnboardingFlow.swift` (row 26 owns it).
- One list across all saved Macs: the sheet lists each saved Mac in turn with one short SSH command each. A Mac that does not answer is one muted line ("MacBook did not answer."), never an error.
- Answer 4: your Macs only. There is no "In the cloud" section.
- Public edition: this screen is the Sessions tab (item 60 hosts it). It must compile without the Assistant, so the job badge and job title come in through an optional provider that the Home edition fills; the public edition shows no badge.
- State per session comes from item 61. Channel filtering is item 63's job; leave the list unfiltered and take a channel filter as an optional parameter.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Sessions/SessionsView.swift`
- `Kessik/Features/Sessions/SessionsSheet.swift`
- `Kessik/Features/Sessions/SessionRow.swift`
- `Kessik/Features/Sessions/ComputersCard.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the files in the read list and item 61's close-out.
3. Build `SessionRow` for the row layout, and `SessionsSheet` for the grouped list with the status sentence, the New session button and the refresh.
4. Group the sessions by state with the order above. Sessions with unknown state go to Your turn without a badge. Shells are tmux sessions that are not Claude.
5. Query every saved Mac in turn (not in parallel on the same SSH connection), with a short timeout. A Mac that fails is one muted line and its previously known sessions move to Earlier with "Mac not reachable".
6. Build `ComputersCard`: per-Mac state lines, the checked-ago time, Check again, a tap to Edit Mac, the Remote row, and the Add a Mac button wired to the existing step flow.
7. Keep today's `SessionsView.swift` as the host (the public Sessions tab and the Home sheet both use `SessionsSheet`). Keep archive restore and the New session folder picker working.
8. Take screenshots with two Macs, one of them offline, at the default size and AX5, in both editions. Check the Add a Mac flow ends at the same place as today.

## Ask before building

Nothing. Answer 4 settled cloud sessions.

## Not in scope, whoever asks

- Cloud sessions of any kind (answer 4).
- Any change to `OnboardingFlow.swift` (row 26), `TailscaleSetup.swift` or the step flow components.
- Channel scoping of the list (item 63), and the bridge jobs read itself (the job badge provider is filled by a later Home-only change if it does not exist yet; say so in the close-out).
- The state reading (item 61).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots with two Macs, one offline; Add a Mac reuses the step flow without changing `OnboardingFlow.swift`.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

Done on 2026-12-10 by Mechanical (Sonnet 5.5), the tier the item names, on branch `row-62-build`. Not merged and not pushed: the board runner lands it.

### What changed and why

- `Kessik/Features/Sessions/SessionRow.swift` (new). The row: an icon well (a small accent spinner for Working, a warning icon for Needs input, a terminal for Shells), the title (the session name, or the job title) and one muted line such as "Stopped 7 min ago · Mini". "Ready for review" is a capsule under the title of a Your turn row. `SessionEntry` and `EarlierEntry` key each row by Mac id and session name, not by the whole value (item 61 note 5). `SessionJobProviding` and the `sessionJobs` environment value are the optional provider: the public edition leaves it nil and shows no badge. Nothing fills it yet. A later Home-only change reads the bridge jobs and sets it.
- `Kessik/Features/Sessions/SessionsSheet.swift` (new). `SessionGrouping.make` (pure, tested) puts the sessions of every saved Mac in Needs input, Working, Your turn (unknown state goes here, no badge), Shells and Earlier (archived sessions of the active Mac, at most 5, and the last known sessions of a Mac that does not answer, marked "Mac not reachable"). `SessionsModel` reads each saved Mac in turn: the active Mac over the shared link, any other Mac over its own login (key or saved password only, 15 s login and 15 s per command) that closes after the read. A Mac that fails is "<name> did not answer." in muted text, never an error. The header sentence is "6 sessions on 2 Macs. 1 needs you." The New session pill opens the folder picker; with more than one saved Mac it is a menu of Macs. `SessionsSheet` takes an optional `channel` filter for item 63 (nil lists every session). The refresh button is at the right of the header. Close at the left comes from the shell's sheet frame (Shell.swift `ShellSheetFrame`); the public tab has none.
- `Kessik/Features/Sessions/ComputersCard.swift` (new). One row per saved Mac: name, "Checked 2 min ago", one state line ("Reachable", "Asleep or off the network", "Tailscale is off on this phone"). A tap opens Edit Mac. Under the card: "Checked just now · Check again". Then Remote (opens `RemoteView`), Open a shell and Connect to another host (both moved here from the old Mac menu), and the Add a Mac pill, which opens `ConnectFlow` unchanged (it ends where it ended before: it saves the Mac and makes it active). "Tailscale is off on this phone" shows when the Mac did not answer, it is saved by a `.ts.net` name or a 100.64.0.0/10 address, and no `utun` interface of this phone holds a tailnet address.
- `Kessik/Features/Sessions/SessionsView.swift`. Now only the host: it keeps every action (start, attach, archive with undo, restore, terminals, the tmux help, the step flow, snippets) and draws `SessionsSheet`. `SessionsView()` keeps its no-argument form, so Shell.swift needs no change to compile. A tap on a session of a Mac that is not the active one makes that Mac active first, then attaches. Removed: the old `SessionRow`, `NewClaudeSessionButton` and the use of `MacMenu`.
- `Kessik/Features/Settings/MacsSection.swift` (not on the item list): one word, `private struct MacFormSheet` became `struct MacFormSheet`, so the Computers tap opens the same Edit Mac sheet. Row 20 owns the file and is COMMITTED, not in flight.
- `KessikTests/SessionsSheetTests.swift` (new, not on the item list): 10 tests, synthetic data only: the groups and the sentence across two Macs, two Macs with the same session name, a row id that ignores state, a Mac that does not answer, the Earlier limit, the channel filter and the job provider, a Mac with no tmux, "2 need you", the lines and ages, the state lines of Computers.

### Shell.swift line needed (item 71 owns the file; the board runner applies it)

In `ShellRoute`, change

`static let macsButton = ShellRoute.macMenu`

to

`static let macsButton = ShellRoute.sessionsSheet`

The route fallback in `route(_:)` then draws the "Macs" button and performs the Sessions sheet, which holds Computers (this closes finding N3 of item 60). `ShellMacsMenu` and `ShellRoute.macMenu` become unused and can go with `MacMenu.swift` in a later clean-up. `KessikTests/EditionTests.swift` lines 99 and 101 assert `macsButton == .macMenu` and `opens == nil`; they change to `.sessionsSheet` and `.sessions` with that line. `MacMenu.swift` is no longer used by `SessionsView`; it was not deleted (not on the item list).

### Gate

- `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17'`: exit 65, KessikTests "Executed 352 tests, with 1 failure", the one failure `ImageUploadTests.testOtherImagesBecomeJPEG`; KessikHomeTests "Executed 115 tests, with 1 test skipped and 0 failures".
- `xcodebuild build -scheme 'Kessik Home'`: exit 0, BUILD SUCCEEDED.
- `scripts/check-public.sh`: exit 0, clean (the personal words half was skipped, no `Config/personal-words.txt`).

### Still owed

- Screenshots (two Macs, one offline, default size and AX5, both editions) were not taken. They need two saved Macs and a live SSH login; no test Mac is set up in the simulator and no personal address belongs in this repository. Zach checks them on the phone.
- Not verified on a live Mac: the read of a second Mac (its own login, the 15 s timeouts), a tap that switches the active Mac before attach, and the tailnet test of the phone.
- Archive from a row works only for sessions on the active Mac (the swipe and the menu). On another Mac the row offers Attach only.
- The Earlier list shows archived sessions of the active Mac only; other Macs' archives are not read (one command each, per the item).
- Home edition: the job provider is empty until a later change fills `sessionJobs` from the bridge, so no "Ready for review" badge and no job title show yet.
- Apply the Shell.swift line and the two test lines above after items 62 and 71 land.

### Fix round 1, 2026-12-10

The audit found 2 blocking and 8 non-blocking findings.

- B1 (login loop), fixed: the sheet never calls `ensureConnected` or starts a login of the active Mac. `SessionsModel.refresh` reads the active Mac only while `link.state == .connected`; otherwise it sets that Mac's state line ("Not logged in", or the failed-state line) and goes on. `.task(id: link.state)` runs a full pass only on `.connected`; any other state runs a light pass (active Mac only). `loaded` is set on every path. Disconnect stays disconnected. Tests: no read and no login when not connected, Disconnect stays disconnected after two refreshes, `loaded` after a light pass.
- B2 (Face ID prompts), fixed: when `LoginGate.isRequired()` or `usesEnclaveKey()` is true, other Macs are not read in the background. They show one muted line, "<name>: open it to check, Face ID is on.", and the state line "Open it to check, Face ID is on". The gate is not changed. Tests: gated Mac skipped, gate off allows the read.
- N1, fixed: archive reloads the archive list and shows the toast with Undo first, then refreshes.
- N2, fixed: a login that finishes after its time limit is closed (`SessionsModel.connect`).
- N3, fixed: the active Mac is read first, then the others.
- N4, fixed: a result of the active Mac is dropped when the active Mac changed during the read; `archived` clears when the active Mac changes and on no tmux. Test added.
- N5, fixed: `SessionsModel.shared` is used by every sheet, so the last known sessions stay across opens and a second read of a Mac does not start while one runs.
- N6, fixed: with Reduce Motion on, Working shows a static icon in place of the spinner.
- Open: N7 Remote shows twice in Kessik Home (the shell sheet header and a Computers row); remove one later. N8 archive works only on the active Mac, and a tap on another Mac's row makes that Mac active, which closes the old Mac's terminals with no warning.

Gate after the fixes: `xcodebuild test -scheme Kessik`, exit 65, KessikTests "Executed 358 tests, with 1 failure" (only `ImageUploadTests.testOtherImagesBecomeJPEG`), KessikHomeTests "Executed 115 tests, with 1 test skipped and 0 failures"; `xcodebuild build -scheme 'Kessik Home'`, exit 0; `scripts/check-public.sh`, exit 0.

Sign-off, 2026-12-10: builder Sonnet 5.5, auditors Opus 5.5 (two separate worktrees), branch row-62-build, relay passes 0, fix rounds 1 (login loop B1 and Face ID prompts B2, blocking, fixed). Fixed after audit 2: light pass during a full pass, logged-out state wording, archive test. MacsSection.swift one-word change and the Shell.swift macsButton line allowed by the board runner. Open: N7 Remote shows twice in Home; N8 archive only on the active Mac, and a tap on another Mac's row closes the old Mac's terminals with no warning; pull-to-refresh ends at once during a read; the Face ID decision is not provable in a unit test because connect always uses the live gate; screenshots with two Macs, one offline, at the default size and AX5; a test against a live second Mac; the job provider for the Home edition (all open).
