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
