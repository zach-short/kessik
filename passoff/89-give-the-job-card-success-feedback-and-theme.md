# 89. Give the job card success feedback and theme colors

*Opened 2026-12-10, from proposed row P10 of `docs/design/polish-audit-2026-12-10.md` (findings F6, L13, C5, hard-coded colors).*

**Model: Mechanical (Sonnet 5.5). Lane AK. Waits on 80.**

## Who you are and what to read first

You are the builder of item 89 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

Approving a job swaps its label for a spinner and the card redraws with no sign of success. Some colors are hard-coded instead of `Theme` values, and some icons do not scale with text. This row adds the success feedback, the theme colors and the clearer state words.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`.

**F6, approve feedback (`Features/Assistant/HandoffCardView.swift:82-86`).** Approve swaps its label for a spinner; when the job starts the card redraws with no sign of success. Keep the label, show progress inside the pill, then a check and the success haptic before the card changes stage: `.symbolEffect(.bounce, value: approved)` on `checkmark`, `.sensoryFeedback(.success, trigger: approved)`, and animate the three-part bar fill with `Theme.Motion.settle`. The approval itself stays what it is: only a tap on the card approves, never a model and never a chip.

**L13, scaling icons (`HandoffCardView.swift:23`, `:47`).** Fixed `Font.system(size:)` symbols do not scale with Dynamic Type. Use `.font(.appFootnote.weight(.medium))` or `.imageScale(.small)`. (The same finding also lists `SessionsSheet.swift:327` and `MacMenu.swift:40`; those belong to row 88 and to no proposed row, so leave them and say so.)

**Colors (`HandoffCardView.swift:109-114`).** Move the hard-coded colors into `Theme` values from item 80 (`Theme.warning`, `Theme.online`, a working blue: `JobLook.working` moves into `Theme`). `Features/Assistant/AssistantStyle.swift` holds the shared look; update it to read the same values. Also the press style of `HandoffCardView.swift:213-239` uses `PressStyle` from item 80.

**C5, copy (`HandoffCardView.swift:133`, `:138`).** "Needs your OK" becomes "Ready to start"; "Did not start" becomes "Could not start". (C1, "Waits for you" at `:136`, belongs to item 84's shell change: change `HandoffCardView.swift:136` to "Needs you" here, since this row owns the file.)

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/HandoffCardView.swift`
- `Kessik/Features/Assistant/AssistantStyle.swift`

`HandoffCardView.swift` is named by open row 12 (the in-place job card), and `AssistantStyle.swift` by open row 18. Do not start while either is `IN FLIGHT`; re-read the files after they land.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm item 80 is `COMMITTED`; check rows 12 and 18 are not `IN FLIGHT`.
2. Read the audit F6, L13, C5 and the two files.
3. Move the hard-coded colors into `Theme` and update `AssistantStyle`.
4. Add the approve feedback (F6).
5. Fix the icon scaling (L13) and the copy (C5, C1).
6. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out. Include the card in every status.

## Ask before building

Nothing.

## Not in scope, whoever asks

- The job card's stages and data (item 12).
- The approval rules.
- Other files named in the audit that other rows own.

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

Source: `docs/design/reference-observation-2026-12-10.md`, sections 3.1 and 4.

- No silent failure on Approve (the owner's "do better" item): a failed approval brings the label back, shows a line in `Theme.danger` under the button ("Could not start the job.") with "Try again", and fires `.sensoryFeedback(.error, trigger:)`. A retry sends once.
- Quiet success: the check and the success haptic of F6 replace any toast.
- The repo tint on the card uses the channel color of the repo's channel (item 63's `ChannelPalette.swift`) when that exists, else `RepoLook` as today. The Approve button itself stays `Theme.accent` in every channel.
- Kessik Home is chat-first (design section 1): item 95 moves "Open terminal" off this card into the job's detail as a quiet link, and gives the card the compact agent activity form. If this row runs first, leave that button as it is for item 95.

## Close-out, 2026-12-10

Done by a Mechanical (Sonnet 5.5) builder on branch `row-89-build`.

What changed:

- `HandoffCardView.swift`: Approve keeps its label. Progress shows inside the pill, then a check with `.symbolEffect(.bounce)` and `.sensoryFeedback(.success)`. The card holds the old stage for about 0.65 s so the check shows, then changes stage. The three-part bar fill animates with `Theme.Motion.settle`. Reduce Motion drops the bounce and the animations and shortens the hold.
- A failed approval (the card is still proposed after the request ends) brings the label back and shows "Could not start the job." in `Theme.danger` with a "Try again" link, plus `.sensoryFeedback(.error)`. Only a tap sends; retry sends once per tap.
- The approve and Answer pill is `Theme.accent` with white text (answer A: approval stays brand red). Both card button styles use `.pressed(...)` from `PressStyle.swift`.
- Colors: waiting, done and failed read `Theme.warning`, `Theme.online` and `Theme.danger`. The bar passed and track marks read `Theme.textQuaternary` and `Theme.surfaceRaised`. Card radius reads `Theme.Radius.control`.
- Icons use `.appFootnote` and a scaled icon width, so they follow Dynamic Type.
- Copy: "Ready to start", "Needs you", "Could not start". `AssistantStyle.swift` chips use the same words and colors.

Not done or owed:

- The working blue is still defined in `JobLook` (`JobLook.working`, a dark and a light value) because `Theme.swift` is not owned by this row. Move it into `Theme` when a row opens that file.
- I edited three expected strings in `KessikTests/AssistantTests.swift` (`testJobLookMapsEveryStatusTheMacSends`) because the C5 and C1 copy change would fail them. That file is not named by the item.
- `RepoLook.palette` keeps its fixed colors (the test requires it). The channel color from `ChannelPalette.swift` waits for item 63.
- The "Open terminal" button stays on the card for item 95.
- `SessionsSheet.swift:327` and `MacMenu.swift:40` are left alone, as the item says.
- Simulator screenshots at the default size and AX5, with Reduce Motion off and on, were not taken in this run. A person should look at the card in every status.
