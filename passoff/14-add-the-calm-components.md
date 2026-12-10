# 14. Add the calm components

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 14 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Default (Opus 5.5). Lane D. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 14 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 6.1 and 6.3, and the row for design row 14 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, item A13. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Default (Opus 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 14 says:

> Calm components (6.3). Add the new components as their own files, button styles in `Theme`, and the `ListRow` wrap change.

The design's own gate for the row: Kessik tests; a preview screenshot of each component at default and AX5.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review item A13 is settled rule for this work.
- Use the APIs in the design 6.3 table as written. `ListRow` changes, it is not replaced: the subtitle wraps at accessibility sizes and the mono option is dropped from rows that show addresses.
- This item touches no hot file and may run beside the home-server items.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `Kessik/Components/PageHeader.swift`
- `Kessik/Components/PageState.swift`
- `Kessik/Components/CalmState.swift`
- `Kessik/Components/CalmCard.swift`
- `Kessik/Components/SkeletonRows.swift`
- `Kessik/Components/CalmButtons.swift`
- `Kessik/Components/InsetQuote.swift`
- `Kessik/Components/ChoiceCard.swift`
- `Kessik/Components/SheetScaffold.swift`
- `Kessik/Components/ListRow.swift`
- `Kessik/Theme/Theme.swift`
- `KessikTests/CalmComponentTests.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-14 -b item-14 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 14`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: Kessik tests; a preview screenshot of each component at default and AX5. Tests use synthetic data only.
6. Run the gate commands in the hand-back until they are green.
7. Take simulator screenshots of every screen this item changes, on the iPhone 17 simulator, at the default text size and at accessibility-extra-extra-extra-large: `xcrun simctl ui booted content_size accessibility-extra-extra-extra-large`, then `xcrun simctl io booted screenshot <file>`; set it back with `xcrun simctl ui booted content_size large`. Check each one against design section 6 (Calm pages): the 6.1 practices, the 6.2 row for that screen and the copy rules. No clipped label, one state at a time, no hostname or IP address outside Edit Mac, no private names.
8. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- Kessik gate: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`. It is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (xcodebuild then exits 65). Any other failure is red.
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- Every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: Kessik tests; a preview screenshot of each component at default and AX5; the screenshot file paths at both text sizes, and one line per screen on how it meets design section 6.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 14`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Done 2026-12-10 by Opus 5.5 (the assigned tier, Default) on branch `row-14-build`, a worktree of kessik based on `main` at 974f1f0.

### What changed and why

Design row 14 asks for the calm components of design 6.3 as their own files, the button styles in `Theme`, and the `ListRow` wrap change. Each clause:

- `PageState.swift`: `PageState` with the five cases of the 6.3 table, and `CalmAction` (title, role `.primary` or `.plain`, run). `PageState.pick(...)` turns the `isLoading` and `loadError` pairs into one state, in the order offline, loading, error, empty, ready. The page gives every sentence, so a raw error never reaches the screen.
- `PageHeader.swift`: `PageHeader(title:, status: Text, trailing:)`, plus a form that takes a `PageState`, and `StatusSentence(_ state:)`. Large title, one muted sentence, no dot or badge (6.1 item 1).
- `CalmState.swift`: one sentence, at most one button, no icon column; a small spinner for loading; nothing for ready (6.1 item 8).
- `CalmCard.swift`: `CardHeaderRow(icon:, title:, subtitle:, chevron:, action:)` and `CalmCard(header:, rows:)`. The card draws a hairline between each pair of rows (iOS 18 `Group(subviews:)`, with a `_VariadicView` path for iOS 17), so pages add no `Divider()` (6.1 item 2).
- `SkeletonRows.swift`: `SkeletonRows(count: 3)`, grey rows in the `ListRow` shape that pulse unless Reduce Motion is on, read as one "Loading".
- `Theme.swift`: `.calmPrimary` (accent capsule, white label) and `.calmPlain` (plain text, no accent). Both wrap at AX5 and keep a 44 point height (6.1 items 3 and 4).
- `CalmButtons.swift`: `CalmActionButton(_:)` draws a `CalmAction` in the style its role asks for.
- `InsetQuote.swift`: `InsetQuote(text:, mono:)`, selectable text set apart by a bar.
- `ChoiceCard.swift`: `ChoiceCard(title:, subtitle:, icon:, selected:, action:)`, the one choice component of review A13. The selected card uses a ring and a lighter fill, not the accent.
- `SheetScaffold.swift`: `SheetScaffold(title:, context:, primary:, secondary:, content:)`. The body scrolls; one primary and at most one plain button stay at the bottom (6.1 item 6). It forces the roles, so a sheet cannot get two filled buttons. On iOS 26 and later it hides the top scroll edge effect, which blurred the title.
- `ListRow.swift`: at accessibility sizes the title and the subtitle wrap in full and the icon moves above the text without the fixed 40 point well. Below those sizes the row is as before. The `monoSubtitle` parameter stays, because removing it breaks `SessionsView.swift`, which this item does not own. Its doc now says that a row that shows an address does not set it.
- `CalmComponentTests.swift`: 9 tests. State order, one action per state, roles, `SheetScaffold` roles, `ListRow` subtitle wrap at AX5 (and one line at the default size), primary label wrap at AX5, and a render of each component at the default size and AX5 in a window of the app on the simulator. Synthetic text only.

### Gates

- `xcodegen generate`: project written.
- `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`: exit 65, "Executed 242 tests, with 1 failure". The one failure is `ImageUploadTests.testOtherImagesBecomeJPEG`, so the gate is green (233 on main plus 9 new).
- Design gate: a preview render of each component at the default size and at AX5 (accessibility-extra-extra-extra-large). The render test saves them when `TEST_RUNNER_KESSIK_SHOT_DIR` is set on the test line. The simulator text size was not changed; it reads `large`.

### Screenshots and how each meets design 6.1

All in `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-14/`, as `<name>-default.png` and `<name>-ax5.png`, dark, 402 points wide:

- `page-header`: large title, one muted sentence, an optional trailing menu; the title and the sentence wrap at AX5.
- `status-sentence`: one sentence, no state word.
- `calm-state`: loading, empty and error each as one centered sentence; only the error has a button; no icon column.
- `calm-card`: header row with icon, title, muted subtitle and chevron; hairlines between rows; at AX5 the icons stack above the text and nothing clips.
- `list-row`: one-line subtitle at the default size, full wrap at AX5.
- `skeleton-rows`: three grey rows in the row shape.
- `calm-buttons`: one filled accent button, one plain button, a disabled filled button; labels wrap at AX5.
- `inset-quote`: plain and mono text in the inset block; wraps at AX5.
- `choice-card`: selected and not selected, no accent; wraps at AX5.
- `sheet-scaffold`: title, one line of context, the control, Save and Cancel at the bottom.

No label clips, each shot shows one state at a time, and no shot holds a hostname, an IP address or a private name.

### New files

`Kessik/Components/PageHeader.swift`, `PageState.swift`, `CalmState.swift`, `CalmCard.swift`, `SkeletonRows.swift`, `CalmButtons.swift`, `InsetQuote.swift`, `ChoiceCard.swift`, `SheetScaffold.swift`, and `KessikTests/CalmComponentTests.swift`.

### What is still owed

- No page uses the new components yet. Rows 15 to 20 apply them.
- The two `monoSubtitle` callers in `SessionsView.swift` (a snippet row and a session row) are row 16's to change.
- `StepFlow`, `StepProgress` and the chat components of 6.3 are not in this row's file list (the chat set is row 19).
- The renders come from a test harness in the simulator, not from `xcrun simctl io booted screenshot` of a page, because no page shows the components yet and this row owns no preview screen.

Sign-off, 2026-12-10: built by Opus 5.5 on row-14-build; audited by Opus 5.5 (non-blocking findings, gate 242 tests with only the HEIC failure). Applied at land: labeled CalmAction init, ListRow trailing padding. Open: the iOS 17 `_VariadicView` path is untested (deployment target 17.0; check once on an iOS 17 simulator, or raise the target to 18.0); `.calmPrimary` capsule is very round at AX5 with two lines (cosmetic); `monoSubtitle` callers belong to row 16.
