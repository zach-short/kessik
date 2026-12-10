# 88. Move Sessions to system list rows, system swipe, an optimistic start and skeletons

*Opened 2026-12-10, from proposed row P9 of `docs/design/polish-audit-2026-12-10.md` (findings T4, T5, T8, F4, F7, M11, M14, N9, C2, C9).*

**Model: Default (Opus 5.5). Lane AJ. Waits on 80.**

## Who you are and what to read first

You are the builder of item 88 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/polish-audit-2026-12-10.md`: the section "How this was checked" and the findings named above.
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

Sessions uses a hand-made swipe and tap gestures with no highlight, covers the screen with a modal spinner while a session starts, and shows nothing until the network answers. This row moves the groups to a system `List`, uses the system swipe, inserts a starting row at once, shows the last known state, and fixes the copy and the alert.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`.

**T4, system rows and swipe (`Features/Sessions/SessionsSheet.swift:447-457`, `Features/Sessions/SessionsView.swift:419-485`).** Session rows use `onTapGesture` and a hand-made swipe: no highlight, no full swipe, no velocity, no haptic at the commit point, and the red is `Color.red` (`:451`). Other lists use the system swipe (`JobsView.swift:121`). Make the session groups rows of a `List`: `List { Section { ForEach ... } }.listStyle(.insetGrouped)`, `.swipeActions(edge: .trailing, allowsFullSwipe: true) { Button(role: .destructive) { ... } label: { Label("Archive", systemImage: "archivebox") } }`, `.swipeActions(edge: .leading) { Button { attach } label: { Label("Open", systemImage: "arrow.right.circle") }.tint(Theme.online) }`. Delete `SwipeToDelete`. The red uses `Theme.danger` from item 80. Add the `.impact(weight: .medium)` haptic for archive. Rows use `RowPressStyle` or the system highlight (T3: `SessionsView.swift:411`, `SessionsSheet.swift:470`, `:485`, `ComputersCard.swift:81`).

**T5, context menu (`Features/Sessions/SessionRow.swift:200-206`).** Today the context menu has no preview. Use `.contextMenu { ... } preview: { ... }`; the preview can be the last lines of the reader transcript.

**T8, refresh button (`SessionsSheet.swift:325-333`).** A custom refresh button (a 13 pt bold arrow in a 32 pt circle) sits beside a title on a page that also has pull to refresh. Remove the button. Keep `.refreshable` (`SessionsView.swift:64`). Add `.sensoryFeedback(.impact(weight: .light), trigger: refreshDone)` when it ends. A session that moves to "Needs input" while the list is open gets `.warning`.

**F4, optimistic start (`SessionsView.swift:487-506`).** Starting a session dims the screen and shows a modal spinner card for several seconds. Insert the new row at once in the Working group with a "Starting" line and its own spinner; the list stays usable. Use an optimistic `SessionEntry` with a `starting` flag; replace it on the next refresh; `.success` haptic when it is live. A failed start removes the row and shows the error toast (N9). A test covers: the starting row appears at once, is replaced once on refresh, and is removed on failure.

**F7, last known state (`Features/Assistant/AssistantView.swift:285-299`, `SessionsSheet.swift:398`).** The first screen waits on the network, the header says "Loading sessions..." and the list is blank. Persist the last sessions summary (names and states only, no message text) and show it dimmed at 0.6 until the refresh lands. Use skeleton rows in the shape of the content (`Components/SkeletonRows.swift`, F3) until the first load when nothing is stored. The `AssistantView.swift` part belongs to rows 12, 18, 63 and 90; here only the Sessions part.

**M11 and T7, zoom from the row (`SessionsView.swift:94-102`).** iOS 18 behind `if #available(iOS 18.0, *)`: `.matchedTransitionSource(id: entry.id, in: ns)` on the row and `.navigationTransition(.zoom(sourceID: entry.id, in: ns))` on the destination, which works on a `fullScreenCover`. Keep the cover, because the terminal needs the edge gestures.

**M14, working spinner (`Features/Sessions/SessionRow.swift:186-188`).** `Image(systemName: "arrow.triangle.2.circlepath").symbolEffect(.rotate, options: .repeat(.continuous))` (iOS 18), with the system spinner on iOS 17.

**N9, alert (`SessionsView.swift:126-130`).** An alert for a failed action becomes the toast from item 80 in its error tone with the `.error` haptic. Keep alerts only for choices that destroy data.

**C2, C9, copy.** `SessionsView.swift:126`: "Mac could not do that" becomes an action name, for example "Could not archive the session". `SessionsSheet.swift:357`, `:363`, `:369`: three gray sentences ("X did not answer.", "X: open it to check, Face ID is on.", "X is not logged in.") become one row per Mac in the Computers card, with the state as its subtitle (the card already has subtitles).

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Sessions/SessionsSheet.swift`
- `Kessik/Features/Sessions/SessionsView.swift`
- `Kessik/Features/Sessions/SessionRow.swift`
- `Kessik/Features/Sessions/ComputersCard.swift`
- `KessikTests/SessionsOptimisticTests.swift` (new)

These four files were owned by row 62 (`DONE`); confirm it is `COMMITTED`. No open row names them. The Sessions sheet is also hosted by `Shell.swift` (item 84 changes its detents); the two rows touch different files and can run in either order.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. Confirm items 62 and 80 are `COMMITTED`; if not, stop.
2. Read the audit findings above and the four files.
3. Move the groups to `List` with the system swipe; delete `SwipeToDelete` (T4). Test the swipe actions first.
4. Add the optimistic start and its tests (F4); the toast for errors (N9, C2).
5. Add the last known state and skeletons (F7); remove the refresh button and add the refresh haptic (T8).
6. Add the context menu preview (T5), the zoom transitions (M11), the working symbol (M14) and the Computers card rows (C9).
7. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

Nothing.

## Not in scope, whoever asks

- The shell's sheet detents (item 84).
- The Assistant lists (item 90).
- The terminal (reader) screen itself.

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

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

Done on 2026-12-10 by Default (Opus 5.5), the tier the item names, on branch `row-88-build`. Not merged and not pushed: the board runner lands it. Items 62 and 80 were `DONE` on `main` before the build.

### What changed and why

- T4, T3: the Sessions sheet is now one system `List` (`.insetGrouped`, compact section spacing, hidden scroll background). The header, the connect card, New session, the skeletons, the groups, Earlier, Snippets, Computers and the Tailscale offer are its sections. Session rows are list buttons with the system highlight. A full swipe to the left archives (active Mac only, `Theme.danger`, medium impact haptic); a swipe to the right opens (`Theme.online`). `SwipeToDelete` is deleted. Computers, Earlier and Snippets rows also use the system highlight in place of `.plain`.
- T5: the session menu has a preview: the title, the line, then the last 14 non-empty lines of the session's screen (`tmux capture-pane`), read over the shared link only when the row's Mac is the active one and the link is up. Another Mac shows the folder. The preview never starts a login. The menu item "Attach" is now "Open", the same word as the swipe.
- T8: the refresh button is gone. `.refreshable` stays; a light impact haptic plays when a pull ends. A session that joins Needs input after the first check plays `.warning` (`NeedsInputSignal`).
- F4: a start inserts a "Starting · <Mac>" row with its own spinner at the top of Working at once; the list stays usable. `StartingCard` and its dim overlay are deleted. The check that finds the session replaces the row (`settleStarts`, `.success` haptic). A failed start removes the row and shows the error toast. After the check that follows a start, the row goes in any case.
- F7: `SessionsModel` stores the last summary in `UserDefaults` (`sessions.lastSummary`, Mac id, session names and states only: no folder, no time, no text). Before the first check of a launch the groups draw from it at 0.6 opacity and are not tappable; the header says "Checking the last known sessions...". With nothing stored, three skeleton rows show until the first check.
- M11, T7: iOS 18 zoom from a session row into its terminal (`matchedTransitionSource` and `.navigationTransition(.zoom)` on the `fullScreenCover`), behind `#available`. Reduce Motion keeps the plain cover. Snippets and the trust flow keep the plain cover.
- M14: Working shows `arrow.triangle.2.circlepath` with `.symbolEffect(.rotate, options: .repeat(.continuous))` on iOS 18, the system spinner on iOS 17, a still symbol with Reduce Motion on.
- N9, C2: the "Mac could not do that" alert and the hand-made toast are gone. Every failed action is the item 80 `Toast` in its error tone (error haptic, 6 s), and its text starts with the action: "Could not start the session.", "Could not open the session.", "Could not archive the session.", "Could not restore the session.". Archive shows the item 80 toast with its Undo action.
- C9: the three gray lines under the groups ("did not answer", Face ID, "not logged in") are gone. Each Mac is one Computers row with its state as the first subtitle line and "Checked ..." under it.

### Item 62 rules kept

The sheet still never starts a login of the active Mac, other Macs are not read when Face ID is on, a light pass during a full pass still sets the active Mac's state, "Not logged in" is unchanged, and archive (swipe and menu) shows only on rows of the active Mac. `SessionsModel.refresh` and `check` keep their logic; the only additions are `passes`, `settleStarts()` and the summary save at the end of a check.

### New files

- `KessikTests/SessionsOptimisticTests.swift`: 8 tests. The starting row shows at once in Working, is replaced once on refresh (one row before and after the settle, the haptic count goes up once), is removed on failure, and stays while no check has seen it; the stored summary holds no folder, loads back, draws stored rows, and drops a Mac that is no longer saved; a refresh stores the summary; the Needs input haptic is quiet on the first pass.

### Gate

- `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`: exit 65, KessikTests "Executed 411 tests, with 1 failure" (only `ImageUploadTests.testOtherImagesBecomeJPEG`), KessikHomeTests "Executed 129 tests, with 1 test skipped and 0 failures".
- `xcodebuild test -scheme 'Kessik Home'` (same destination and flags): exit 0, "Executed 129 tests, with 1 test skipped and 0 failures".
- `scripts/check-public.sh`: exit 0, clean (personal words half skipped, no `Config/personal-words.txt`).

### Still owed

- Screenshots at the default size and AX5, Reduce Motion off and on: only the no-Mac state was seen in the simulator (header and Add Mac card draw correctly in the List). Session rows, the swipe, the menu preview, the zoom, the starting row and the stored rows need a live Mac with tmux sessions; no test Mac is set up in the simulator. The owner checks them on the phone.
- Not verified on a device: that the connect card's two buttons in one list row each take their own tap, and the look of the toast over the shell's floating tab bar.
- Pull to refresh still ends at once while another check runs (item 62 open note), so its haptic can come early.
- Open from item 62, unchanged: N7 Remote twice in Home, N8 a tap on another Mac's row closes the old Mac's terminals.

### Fix round 1, 2026-12-10

- B1, fixed: a check no longer replaces the stored summary. `StoredSessions.merging(answered:macs:)` puts in only the Macs that answered in the pass. A Mac that was not read, was skipped for Face ID or did not answer keeps its stored entry, and a Mac that is no longer saved goes. The dimmed rows now end on `SessionsModel.showsLive`, which turns on after a full pass or when the active Mac answers, not on `loaded`. A light pass while the link is down keeps them; the header then says "Last known sessions. Log in to update them." The Needs input haptic counts passes only once `showsLive` is on, so the first live list is quiet. Tests: a cold model with a saved summary keeps the summary and the dimmed rows after a light pass while not connected; a full pass ends the dimmed rows and keeps a Mac that did not answer; the merge replaces only Macs that answered. `testRefreshStoresTheSummary` is replaced; no test fills `lastKnown` by hand.
- N2, fixed: a session that starts before the first check shows its Starting row at the top of Working over the stored rows, at full strength.
- N4, fixed: VoiceOver reads a stored row as "<name>, last known: <state> · <Mac>".
- N5, fixed: when the Mac answers started or already running and no check settled the row, the success haptic still plays once.
- N1 and N3: open, as the audit reported them.

Gate after the fixes: `xcodebuild test -scheme Kessik`, exit 65, KessikTests "Executed 413 tests, with 1 failure" (only `ImageUploadTests.testOtherImagesBecomeJPEG`), KessikHomeTests "Executed 129 tests, with 1 test skipped and 0 failures".

Audited by Opus 5.5: B1 fixed, N2, N4, N5 fixed, N1 and N3 open. Signed off 2026-12-10.
