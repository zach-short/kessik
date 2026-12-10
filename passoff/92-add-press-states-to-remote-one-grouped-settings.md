# 92. Add press states to Remote, one grouped Settings list and a shorter launch

*Opened 2026-12-10, from proposed row P13 of `docs/design/polish-audit-2026-12-10.md` (findings T11, N10, M13).*

**Model: Light (Haiku 5.5). Lane AN. Waits on 80.**

## Who you are and what to read first

You are the builder of item 92 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

Remote keys do not move under a finger, Settings opens as five separate cards, and a splash plays on every launch. This row presses the keys, groups the Settings list and shortens the launch.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`.

**T11, Remote keys (`Features/Remote/RemoteView.swift:265-281`).** Remote buttons are `.plain`. The haptic fires (`:63`), but the key does not move. Use `PressStyle(scale: 0.94)` from item 80 on each key, as a hardware key would. Keep the existing haptic.

**N10, Settings (`Features/Settings/SettingsView.swift:45-133`).** Five sections of one row each, so Settings opens as five separate cards. Use one grouped section for the five pages, with the edition and the version in the footer: `Form { Section { ... five NavigationLinks ... } footer: { Text(version) } }`. The pages and their order do not change.

**M13, launch (`App/KessikApp.swift:31-37`, `Components/SplashView.swift:15-19`).** A Lottie splash plays on every launch before the first screen. Play it on a cold install only: gate on an `@AppStorage("hasSeenSplash")` flag, and use `.transition(.opacity.combined(with: .scale(scale: 1.04)))` to leave. If the owner wants it on every launch, cap it at 0.6 s with the same transition. Do the first, the cold install gate, unless the owner says otherwise; ask only if the choice is not clear from the code.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Remote/RemoteView.swift`
- `Kessik/Features/Settings/SettingsView.swift`
- `Kessik/App/KessikApp.swift`
- `Kessik/Components/SplashView.swift`

`KessikApp.swift` is named by open row 40 and was named by row 60 (`DONE`). Do not start while row 40 is `IN FLIGHT`. No open row names the other three files. (Row 26, demo mode, edits onboarding and may touch the launch path; check it is not `IN FLIGHT`.)

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Light (Haiku 5.5)). If it differs, stop and say so. Confirm item 80 is `COMMITTED` and row 40 is not `IN FLIGHT`.
2. Read the three findings above and the four files.
3. Apply `PressStyle(scale: 0.94)` to the Remote keys (T11).
4. Group the Settings list (N10).
5. Gate the splash on a cold install (M13).
6. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out.

## Ask before building

Nothing, unless the cold install gate does not fit how the app starts; then ask.

## Not in scope, whoever asks

- Any other Settings page content.
- A new splash animation.
- Remote layout.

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

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, section 5 (settings rows say what a setting does). `SettingsKey.hapticsEnabled` is read by the terminal, the reader and the menu option bar, and the newer rows put their haptics behind it too, so its label is too narrow. In `SettingsView.swift`, rename the toggle "Haptics on key taps" to "Haptics", and add a footer to its section: "Small taps when you press a key, send a message or finish an action. Turn this off to keep the phone still." Nothing else changes.
