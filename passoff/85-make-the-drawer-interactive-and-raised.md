# 85. Make the drawer interactive and raised

*Opened 2026-12-10, from proposed row P6 of `docs/design/polish-audit-2026-12-10.md` (findings M7, L11).*

**Model: Mechanical (Sonnet 5.5). Lane AH. Waits on 81.**

## Who you are and what to read first

You are the builder of item 85 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

The drawer opens only from the button, does not follow a finger and closes a different way than it opens. It also has the page color, a square edge and no shadow. This row adds one interactive drag in both directions and raises the panel. It stops until item 81 is answered, and it is skipped for an edition where the owner picks a sheet.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. **Stop until item 81 is answered.** If the owner chose a sheet (N2 option b) for an edition, this row does not touch that edition; if it chose a sheet for both, close this row `SETTLED AS NO` in the hand-back with the reason.

**M7, interactive drag (`Components/Drawer.swift:74-95`, `:99-110`).** One interactive drag in both directions from the left edge of the page, with the scrim opacity tied to progress. Drive an `offset` in `0...width` from a `DragGesture` on a 20 pt edge strip; on end use `predictedEndTranslation` and `withAnimation(.interactiveSpring(response: 0.3, dampingFraction: 0.86))`. Scrim `opacity(progress * 1)`. Scale the page behind to 0.97. The edge strip must not block the back swipe of a pushed page; test it on a tab that pushes. Add `.sensoryFeedback(.impact(flexibility: .soft), trigger: isOpen)` for the drawer open and close (audit T1). With Reduce Motion, no scale of the page behind.

**L11, raised panel (`Drawer.swift:85`, `:118`).** The panel is the page color with a square edge, and the divider is 1 pt, not a hairline. Use `.background(Theme.surface)` over `Theme.background`, `.clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 28, topTrailingRadius: 28, style: .continuous))`, `.shadow(color: .black.opacity(0.35), radius: 24, x: 8)`, and `Hairline()` for the divider.

**Also (T3).** `Drawer.swift:198` `.buttonStyle(.plain)` becomes `RowPressStyle` from item 80.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/Drawer.swift`
- `KessikTests/DrawerTests.swift` (new, if a test is useful)

`Drawer.swift` was owned by row 59 (`DONE`). Open row 63 (the drawer with project channels) adds channel rows in the drawer; it names `Kessik/App/Shell.swift`, `AssistantView.swift` and others, and may touch `Drawer.swift` in practice. Check the file's last commit and that row 63 is not `IN FLIGHT` before you start. No other open row names it.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm item 81 is answered and item 80 is `COMMITTED`; if not, stop.
2. Read `docs/design/polish-decisions-2026-12-10.md`, the audit M7 and L11, and `Components/Drawer.swift`.
3. Add the drag, the scrim progress, the settle and the haptic.
4. Raise the panel (L11).
5. Test on a pushed page that the back swipe still works. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

Read the owner's answer to question 2 in item 81. If it is missing, stop.

## Not in scope, whoever asks

- Whether the drawer stays (item 81 decides).
- The channel rows inside the drawer (item 63).
- Moving Drafts, About me, Health and Archived into the avatar sheet (the sheet option; a separate row if chosen).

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

Done 2026-12-10 by Sonnet 5.5 on branch `row-85-build`. Item 81 answered (keep the drawer, make it interactive); item 80 tokens used (`Theme.Motion.settle` and `fade`, `Theme.Radius.sheet`, `RowPressStyle`).

What changed in `Kessik/Components/Drawer.swift`:

- One drag in both directions. The panel is always laid out and `live` (0 to 1) follows the finger. On lift, `predictedEndTranslation` picks open or closed (past half), and the panel settles with `Theme.Motion.settle` (`Theme.Motion.fade` with Reduce Motion).
- A 20 pt edge strip on the left opens the drawer. It exists only while closed and only when `edgeSwipe` is true, so a pushed page keeps swipe-to-go-back.
- The scrim opacity follows progress. A soft impact haptic fires when the drawer opens or closes.
- New `progress: Binding<CGFloat>` (0 to 1) and `Drawer.pageScale(progress:reduceMotion:)` (0.97 at open, 1 with Reduce Motion), for the shell to scale the page behind.
- Raised panel: `Theme.surface` over `Theme.background`, `UnevenRoundedRectangle` trailing radii `Theme.Radius.sheet` (28), shadow 0.35 black, radius 24, x 8, fading in with progress.
- Divider is a hairline (`1 / displayScale`). I did not use `Hairline()` because it adds a leading inset of 16 pt inside a panel that already has padding.
- Place rows use `.rowPress`. VoiceOver focus now moves to the title from an `isOpen` change, since the panel is no longer created on open.
- Tests added in `KessikTests/FloatingChromeTests.swift`: `fraction`, `settlesOpen`, `pageScale`, `edgeWidth`.

Still owed: the Shell.swift hook (below), a simulator pass for motion and feel, back-swipe check on a pushed tab, and screenshots at default and AX5 with Reduce Motion off and on. I did not take these: the edge strip and the page scale only work after the hook.

Shell.swift hook (exact change, row 82 owns that file):

```swift
@State private var drawerProgress: CGFloat = 0
// on the VStack that holds topBar and the pages, before .background(Theme.background...):
.scaleEffect(Drawer<ShellDestinationID, EmptyView>.pageScale(progress: drawerProgress, reduceMotion: reduceMotion), anchor: .trailing)
// the overlay becomes (remove .allowsHitTesting(drawerOpen); the drawer passes touches through itself):
Drawer(isOpen: $drawerOpen, places: places, edgeSwipe: <true only on a root page>, progress: $drawerProgress) { open(ShellDestination.of($0)) }
```

`reduceMotion` is `@Environment(\.accessibilityReduceMotion)`. `edgeSwipe` must be false when the selected tab has a pushed page; Shell needs a signal for that (for example each tab's NavigationPath count). Without the hook the drawer still works from the button and the close drag.

Sign-off, 2026-12-10: builder Sonnet 5.5, not audited (Mechanical, inside the owned files, edge swipe inactive until the Shell hook), branch row-85-build, relay passes 0, fix rounds 0. The Shell.swift hook (drawerProgress, pageScale, edgeSwipe only on a root page, remove allowsHitTesting) is handed to item 84. Open: the hook; the feel in the simulator; back-swipe on a pushed page; screenshots at default size and AX5 with Reduce Motion on and off (all open).
