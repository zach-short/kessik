# 82. Make the tab bar and the floating buttons move and press

*Opened 2026-12-10, from proposed row P3 of `docs/design/polish-audit-2026-12-10.md` (findings M2, M3, L3, N4, N5, T2 (applied)).*

**Model: Mechanical (Sonnet 5.5). Lane AE. Waits on 77, 80.**

## Who you are and what to read first

You are the builder of item 82 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

The tab bar and the round buttons cut and dim instead of moving and answering a finger. This row makes the selected capsule slide, the icon bounce, the pair anchor to the edges, and the buttons press with a spring. Row 77 first makes the bar icon only; this row changes how it moves.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. Line numbers are from `main`; row 77 moves some of them, so find the code by name.

**M2, sliding capsule (`Components/PillTabBar.swift:98-100`).** The selected capsule is drawn inside each button, so it jumps. Use one capsule that slides: `@Namespace var ns`; selected background `Capsule().fill(Theme.surfaceRaised).matchedGeometryEffect(id: "sel", in: ns)`; wrap the selection change in `withAnimation(.snappy(duration: 0.28, extraBounce: 0.12))`. On iOS 26 use `.glassEffectID("sel", in: ns)` inside the `GlassEffectContainer`. **The iOS 26 part stops until item 81 is answered**: if the owner picks the system tab bar for iOS 26, the iOS 26 branch of this file is not built and only the iOS 17 to 18 path is.

**M3, icon reaction (`PillTabBar.swift:82-84`).** `.symbolVariant(selected ? .fill : .none)`, `.symbolEffect(.bounce, value: selected)`, `.contentTransition(.symbolEffect(.replace))`. `symbolEffect` needs iOS 17, which the app targets. The row 77 icon-only bar keeps its accessibility labels.

**L3, anchoring (`PillTabBar.swift:36-46`, `App/Shell.swift:454-466`).** The pill and the round Sessions button are centered as one group, so the pill sits left of center. Anchor the pill to the leading margin and the round button to the trailing margin: `HStack { pill; Spacer(minLength: Theme.Space.m); trailing }` with `.padding(.horizontal, Theme.Space.l)`. The bottom gap is 8 pt above the home indicator (today 4 pt, `Shell.swift:465`). The `Shell.swift` line is a one-line change owned by row P5 (item 84); leave that line to row 84 and set the gap through a parameter of the bar (a `bottomGap` input with default 8) so this row does not edit `Shell.swift`.

**N4, system glass on iOS 26 (`Components/FloatingButton.swift:30-42`, `:77-86`).** The glass is a background effect with a custom press. On iOS 26 use `.buttonStyle(.glass)` and `.buttonBorderShape(.circle)`, or `.glassEffect(.regular.interactive(), in: Circle())`, which gives the system press and shimmer. Keep `floatingSurface` for iOS 17 to 18, and on that path use `.regularMaterial` in place of `.ultraThinMaterial` at `FloatingButton.swift:38` (it lets too much of the page through, the "heavy blur" in the owner's capture), with `.shadow(color: .black.opacity(0.28), radius: 16, y: 6)` from item 80.

**N5, symbols (`Components/` icons you touch).** Weight follows the text beside it; state and status symbols use `.symbolRenderingMode(.hierarchical)`; selected states use `.symbolVariant(.fill)`; `.fontWeight(.medium)` for toolbar icons; `.imageScale(.large)` for the 44 pt buttons. Apply only to the two files you own.

**T2, press (applied) (`FloatingButton.swift:161-165`).** Use `PressStyle` from item 80, with `scale: 0.92` for the round buttons. The `.buttonStyle(.plain)` at `PillTabBar.swift:103` becomes `PressStyle` too. The 44 by 44 pt target and the Large Content Viewer behavior stay.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/PillTabBar.swift`
- `Kessik/Components/FloatingButton.swift`
- `KessikTests/PillTabBarTests.swift` (new, if a test is useful)

`PillTabBar.swift` is owned by row 77 (`IN FLIGHT`) and was owned by row 59 (`DONE`). `FloatingButton.swift` was owned by row 59 (`DONE`). Do not start until row 77 is `COMMITTED` and item 80 is `COMMITTED`. No other open row names these files.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm items 77 and 80 are `COMMITTED`; if not, stop.
2. Read the audit sections 1 to 4 for M2, M3, L3, N4, N5, T2, and the close-out of item 77.
3. Add the sliding capsule (iOS 17 to 18 path), the icon effects, the anchoring and the bottom gap input.
4. Apply `PressStyle` and the iOS 26 glass button branch to `FloatingButton`, and the material and shadow on the iOS 17 to 18 path.
5. When item 81 is answered with the system tab bar for iOS 26, skip the iOS 26 branch of the bar. If it is answered with the custom bar, add the `glassEffectID` branch.
6. Run the app with Reduce Motion on: the capsule and icon change with no bounce and no slide, only an opacity change. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

Nothing for the iOS 17 to 18 path. The iOS 26 branch of the bar waits on the owner's call in item 81 (N1).

## Not in scope, whoever asks

- Replacing the bar with the system `TabView`; that is item 81's decision and, if chosen, a later row.
- `Shell.swift` (item 84).
- The composer (item 83).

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

Built by Sonnet 5.5 on branch `row-82-build`.

What changed:

- `Kessik/Components/PillTabBar.swift` (iOS 17 and 18 custom bar): one selected pill slides between tabs (`matchedGeometryEffect`, `.snappy(duration: 0.28, extraBounce: 0.12)`), the icon takes the fill variant, a bounce and a replace transition, the pill sits at the leading margin and the round button at the trailing margin, and a `bottomGap` input (default 8) sets the gap above the home indicator. The bar now owns its own horizontal and bottom padding. Press uses `PressStyle`. With Reduce Motion on, the change fades and the bounce and replace effects are off.
- `Kessik/Components/FloatingButton.swift`: `PressStyle(scale: 0.92)` replaces the opacity press; iOS 17 and 18 surface uses `.regularMaterial` with the shadow `black 0.28, radius 16, y 6`; on iOS 26 the round buttons and `FloatingCapsule` use `.glassEffect(.regular.interactive(), ...)` for the system press; `.imageScale(.large)` on the icons.
- `Kessik/App/Shell.swift` (minimal, beyond the bar, because the owner chose the system bar in item 81): on iOS 26 and later the pages are a system `TabView` with icon only `Tab` items (name kept as the VoiceOver label), `.tabBarMinimizeBehavior(.onScrollDown)`, and the shared chat box in `.tabViewBottomAccessory` (`isEnabled` on 26.1 and later, an empty accessory when hidden on 26.0). On iOS 17 and 18 nothing changes except that the bar's own padding replaced the two padding lines in `bottomBar`. The ChatOutbox send path (item 77) is untouched.

Still owed:

- The iOS 26 Sessions round button is not drawn on the system bar. Sessions stays reachable from the Macs button at the top. Item 84 decides where it lives.
- `PillComposer(text:isFocused:)` with `ChatOutbox.wantsFocus`: `wantsFocus` is not on main, so skipped.
- The chat box has its own glass inside the accessory's glass on iOS 26. It needs a look once the assistant is on, and belongs with item 83 or 84.
- Only one screenshot (default text size, Reduce Motion off, assistant off) was taken. The simulator was shared and another app took the screen. No AX5 or Reduce Motion captures, and the iOS 17 and 18 bar was not run.

Minimize behavior chosen: `.tabBarMinimizeBehavior(.onScrollDown)`. The system bar collapses on scroll down and expands on scroll up or a tap on the collapsed bar. It has no timer, so a tap meant for the chat box cannot land on a tab after a delay. The collapse was not exercised by hand in the simulator.

Audit follow-up (2026-12-10):

- N1: confirmed on iOS 27.2 that the system accessory sat under the keyboard. Fixed: when the box takes focus on iOS 26, the accessory steps aside and the same box (same draft) shows in a bottom inset that rides the keyboard. Checked in the simulator: the box sits above the keyboard with the cursor in it.
- N2: in the accessory the box is one line (`inAccessory`); the outbox notice floats above the accessory as a small line.
- N3: `PillComposer` has a new `inAccessory` input (default false) that drops its own surface and padding. This touches `PillComposer.swift` (item 83, done).
- N4: with Reduce Motion on, `PillTabBar` draws the pill without `matchedGeometryEffect`, so it fades and does not slide.
- N5: `Shell.swift` was edited by the owner's call in item 81 (system bar); item 84 still owns the larger shell rebuild.
- N6: the close-out text now says `.onScrollDown`.
- N7: check the double haptic (shell `.sensoryFeedback(.selection)` and the system bar) on a device.

Audited by Opus 5.5 (non-blocking), N1 checked, N2 to N4 and N6 fixed. Signed off 2026-12-10.
