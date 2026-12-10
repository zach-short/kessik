# 80. Add the motion, radius, color and haptic tokens, the press styles and one toast

*Opened 2026-12-10, from proposed row P1 of `docs/design/polish-audit-2026-12-10.md` (findings M8, M9 (component), T2, T3 (styles), L4, L5, L6, L7, L12, F8 (token)).*

**Model: Mechanical (Sonnet 5.5). Lane AC. Waits on -.**

## Who you are and what to read first

You are the builder of item 80 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

The audit found that the app moves, presses and colors each part its own way: bare `withAnimation { }` calls, opacity-only press states, seven corner radii, a flat card, a low-contrast tertiary text color, and three copies of one toast. This row adds the shared tokens and styles that the later rows use. It changes no screen layout on its own.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Each finding below gives the file and line on `main` at commit `4984a75` (lines may have moved; find the code by name), the change and the exact API. Paths are relative to `Kessik/`.

**M8, motion scale.** Many bare `withAnimation { }` calls use the default curve, which differs from the springs in the shell. Add `Theme.Motion` to `Theme/Theme.swift`:

```swift
enum Motion {
    static let quick = Animation.snappy(duration: 0.2)
    static let standard = Animation.snappy(duration: 0.3)
    static let settle = Animation.spring(duration: 0.45, bounce: 0.18)
    static let fade = Animation.easeOut(duration: 0.18)
}
```

This row only adds the tokens. The bare calls live in files that other rows own (`AssistantView.swift:61`, `:84`, `:332`, `:338`, `:346`, `:356`, `:360`; `JobsView.swift:64`, `:76`, `:197`, `:226`, `:229`; `SessionsView.swift:265`, `:288`, `:309`, `:313`, `:594`, `:600`; `DraftsView.swift:98`, `:168`; `DeletedChatsView.swift:60`, `:68`, `:85`, `:114`). The owning row replaces each bare call with `Theme.Motion.standard`. Do not edit those files here.

**M9, one toast.** Three copies of one toast exist (`AssistantView.swift:112-131`, `JobsView.swift:89-108`, `SessionsView.swift:136-155`). Each slides with the default curve and overlaps the floating bar. Add `Components/Toast.swift`: one `Toast` view and one `View` modifier that shows it above the bottom chrome. Transition: `.transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96)))`, animation `Theme.Motion.settle`, feedback `.sensoryFeedback(.success, trigger: toastID)` (use `.error` for the error tone). Place it with `safeAreaInset(edge: .bottom)` so it sits above the bar. The three screens switch to it in their own rows (P9, P11 and the Assistant rows); this row only builds it, with a preview and a test for the tone-to-haptic choice.

**T2, press style.** Pressed state is opacity only today (`Theme/Theme.swift:109-144`, `:122`, `:141`; `Components/FloatingButton.swift:161-165`; `Features/Assistant/HandoffCardView.swift:213-239`). Add `Components/PressStyle.swift` with one `PressStyle` (a `ButtonStyle`) with a `scale` parameter:

```swift
.scaleEffect(configuration.isPressed ? scale : 1)   // default scale 0.97
.opacity(configuration.isPressed ? 0.85 : 1)
.animation(.snappy(duration: 0.15), value: configuration.isPressed)
```

Round floating buttons use `scale: 0.92`. Remote keys use `0.94` (row P13). Make the existing styled buttons in `Theme/Theme.swift` and `Components/CalmButtons.swift` use it. Leave `FloatingButton.swift:161-165` and `HandoffCardView.swift:213-239` to the rows that own those files (P3, P10). On iOS 26 the floating buttons later use `.glassEffect(.regular.interactive(), in: Circle())`; that is row P3.

**T3, row press.** `.buttonStyle(.plain)` shows nothing under a finger (the audit lists 16 call sites in files that other rows own: `PillTabBar.swift:103`, `PillComposer.swift:124`, `:155`, `Drawer.swift:198`, `CalmCard.swift:27`, `ChoiceCard.swift:69`, `ChatView.swift:110`, `AssistantView.swift:200`, `:220`, `JobsView.swift:175`, `DraftsView.swift:52`, `ComputersCard.swift:81`, `RemoteView.swift:281`, `SessionsView.swift:411`, `SessionsSheet.swift:470`, `:485`). Add `RowPressStyle` in `Components/PressStyle.swift`: `.background(configuration.isPressed ? Theme.surfaceRaised : .clear)` with `.animation(Theme.Motion.quick, value: configuration.isPressed)`. The owning rows adopt it. Inside a `List`, drop the custom button and use the system row highlight (`listRowBackground` plus a `Button` with the default style). `CalmCard.swift` and `ChoiceCard.swift` are not owned by any proposed row; if you change their `.plain` styles, say so in the close-out and check the board for a clash first.

**L4, radii.** Seven radii are in use (`Theme/Theme.swift:32-34` has 14 and 10; `HandoffCardView.swift:68`, `:71` use 12; `ChatView.swift:302` uses 18; `AgentChatView.swift:437` uses 14 and `:499` uses 22; `Onboarding/RemoteSetup.swift:180` uses 7; `PillComposer.swift:113` uses 26). Add `Theme.Radius` with four tokens, all drawn with `style: .continuous`: `chip` 8, `control` 12, `card` 20, `sheet` 28, plus `Capsule`. Bubbles use `card` (20). The inner radius of a nested shape equals the outer radius minus the padding, with a floor of 8. Keep the old `Theme` radius names as aliases that point at the new tokens, so no other file breaks. On iOS 26 nested shapes can use `ConcentricRectangle()` with `.containerShape(...)` on the card; note this in a comment, do not apply it here.

**L5, surfaces.** `Theme/Theme.swift:96-99`: a card is a 4.5 percent white fill with a 1 pt stroke. In dark mode drop the stroke and raise the fill: `surface` white 0.06, `surfaceRaised` white 0.10. Keep a hairline only in light mode. Add a `floatingShadow` helper: `.shadow(color: .black.opacity(0.28), radius: 16, y: 6)` for floating parts on iOS 17 to 18, and note that `FloatingButton.swift:38` should use `.regularMaterial` in place of `.ultraThinMaterial` (that file belongs to row P3).

**L6, tertiary text.** `Theme/Theme.swift:18`: `textTertiary` is white at 35 percent on a near-black page, a contrast of about 2.9 to 1, and it carries real text (section labels, times, "No chats yet", "did not answer" lines). Raise it to pass 4.5 to 1: dark `white(0.50)`, light `black(0.52)`. Add `textQuaternary` at the old value (0.35) for chevrons and other marks that are not text. Then check every use of `textTertiary` in a `grep`: any use for a chevron or a divider mark moves to `textQuaternary` (that edit is allowed even in a file this row does not own, one line each, and is named in the close-out; stop and ask if it touches a file that is IN FLIGHT).

**L7, type.** `Theme/Theme.swift:157-206`: Outfit is used at every size. Keep Outfit for titles and headlines. `appBody`, `appSubheadline`, `appFootnote`, `appCaption` and `appCaption2` return `Font.system(style)`. Titles keep `.custom("Outfit", size:relativeTo:)` with `.tracking(-0.4)` on `largeTitle` and `title`. Three weights: bold for titles, semibold for row titles and buttons, regular for the rest. Dynamic Type handling in the components stays as it is.

**L12, section labels.** `Components/SectionLabel.swift:9-12` is upper case, tracked, 12 pt semibold in the tertiary color (the Material "overline" style). Change to sentence case: `.font(.appFootnote.weight(.semibold))`, `Theme.textSecondary`, no `uppercased()`, no tracking.

**F8, danger color (token only).** `Components/Notice.swift:23-29` shows an error as a card in the accent red, the same red as the primary button, and `Components/Notice.swift:27` uses the accent. Add `Theme.danger`. The audit proposes dark `rgb(1.0, 0.55, 0.30)` (orange-red), because `rgb(1.0, 0.45, 0.42)` is too close to the accent, or moving the accent instead. **This is an owner's call (item 81).** Build every other finding now. Build F8 only after item 81 is answered. If 81 is not answered when you reach the F8 step, stop on that step, finish and commit the rest, and say so in the hand-back.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Theme/Theme.swift`
- `Kessik/Components/PressStyle.swift` (new)
- `Kessik/Components/Toast.swift` (new)
- `Kessik/Components/CalmButtons.swift`
- `Kessik/Components/SectionLabel.swift`
- `Kessik/Components/Notice.swift`
- `KessikTests/ThemeTokenTests.swift` (new; tests for the toast tone and the contrast value)

`Theme/Theme.swift` was owned by row 59 (`DONE`, not yet committed); confirm it is committed before you start. No open row names the other files. `Components/Notice.swift` and `Components/CalmButtons.swift` have no other owner.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm row 59 is `COMMITTED` on the board.
2. Read the audit sections 1 to 3 and the files above. Confirm the line numbers still match `main`.
3. Add `Theme.Motion`, `Theme.Radius`, `textQuaternary` and the shadow helper; change `textTertiary`, the card fills and the font functions (L6, L5, L7). Keep the old names as aliases.
4. Add `PressStyle` and `RowPressStyle`; make the styled buttons in `Theme.swift` and `CalmButtons.swift` use `PressStyle`.
5. Add `Toast` with its modifier and a preview.
6. Change `SectionLabel` (L12).
7. After item 81 is answered: add `Theme.danger` and make `Notice` use it (F8).
8. Write a short test file: toast tone to haptic, the contrast of `textTertiary` against `Theme.background` is at least 4.5, and the `Radius` values.
9. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out. Include the Chat tab, the Assistant tab and a screen with a toast, in dark and light mode.

## Ask before building

Only the F8 danger value. It is item 81's owner's call. Everything else is fixed by the audit.

## Not in scope, whoever asks

- Applying the tokens in files that other rows own (the replacement of bare `withAnimation` calls, the `.plain` button styles, the three toast copies). Each owning row does its own.
- Any layout change.
- The tab bar, composer, shell, drawer and chat files.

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

Done when: the tokens, styles and toast build and the gates are green. Model: Sonnet 5.5. Branch: `row-80-build`.

What changed:

- `Theme.Motion` (quick, standard, settle, fade), `Theme.Radius` (chip 8, control 12, card 20, sheet 28), `Theme.danger`, `Theme.textQuaternary`, `Theme.cardStroke` and a `floatingShadow()` helper. `Theme.corner` and `Theme.cornerSmall` are aliases (20 and 12). The old values were 14 and 10, so cards and small wells are a little rounder everywhere until the owning rows tune them.
- Surfaces: `surface` white 0.06 and `surfaceRaised` white 0.10 in dark mode. Cards use `cardStroke`, which is clear in dark mode. `Theme.stroke` keeps its old value for other uses.
- `textTertiary` is now dark white 0.50 and light black 0.58 (the brief said 0.52; 0.52 measured about 4.2 to 1 on the light page, so it is 0.58). A test checks 4.5 to 1 in both themes. `CalmCard` chevron and the `ChoiceCard` unselected ring moved to `textQuaternary`. The other `textTertiary` uses were left; the typing dots in `ChatView.swift:323` are a mark and should move to `textQuaternary` in row 77's or P7's file.
- Type: text styles use the system face; titles keep Outfit and are bold (`appTitle3` and `appHeadline` semibold). The `.tracking(-0.4)` on large titles is not done: `Font` cannot carry tracking, so it needs a `Text` modifier at the call site.
- New `Components/PressStyle.swift`: `PressStyle(scale:)`, `RowPressStyle`, `.press`, `.press(scale:)`, `.rowPress` and a `pressed(_:scale:)` modifier. `CalmPrimaryButtonStyle` and `CalmPlainButtonStyle` use it. `CalmButtons.swift` needed no edit.
- New `Components/Toast.swift`: `ToastMessage`, `Toast`, and `.toast($message)` (safeAreaInset, settle animation, tone to haptic, clears after 3 s), with a preview.
- `SectionLabel`: sentence case, footnote semibold, secondary color.
- F8: item 81 answered, so `Notice` error tone uses `Theme.danger` (dark rgb 1.0, 0.55, 0.30; light rgb 0.80, 0.30, 0.05). The per channel accent is not built.
- New `KessikTests/ThemeTokenTests.swift` (toast tone to haptic, radii, contrast).

Files outside the owned list, one line each: `Components/CalmCard.swift`, `Components/ChoiceCard.swift`. Neither is in flight.

Still owed: simulator screenshots (default size and AX5, Reduce Motion, dark and light) were not taken in this session. The owning rows adopt the tokens, `.rowPress`, and the toast.

Sign-off, 2026-12-10: builder Sonnet 5.5, auditor Opus 5.5 (separate worktree), branch row-80-build, relay passes 0, fix rounds 0. Fixed after the audit: toast action and duration, VoiceOver announcement, Reduce Motion, light secondary above tertiary, chevrons to textQuaternary in six files, RowPressStyle shape and tap area. Files outside the owned list (CalmCard, ChoiceCard and the six chevron files) allowed by the board runner. Open: title tracking per call site; screenshots at default size and AX5, dark and light, Reduce Motion on and off; dark tertiary on the raised fill is 4.49 to 1; danger and the brand red differ by hue only in light mode; AgentChatView corners change to 20 through the alias (item 76 to check) (all open).
