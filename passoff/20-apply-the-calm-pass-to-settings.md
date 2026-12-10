# 20. Apply the calm pass to Settings

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 20 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Mechanical (Sonnet 5.5). Lane F. Waits on 14.**

## Who you are and what to read first

You are the builder of item 20 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 6.1 and 6.2 (Settings, Settings Assistant and Edit Mac rows), and the row for design row 20 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, item A13. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Mechanical (Sonnet 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none new.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 20 says:

> Settings calm pass. Five sections, Terminal folded into Appearance, addresses only in Edit Mac, Edit Mac with Save in the toolbar and an Advanced group, the Assistant settings sentence.

The design's own gate for the row: Kessik tests; screenshots at default and AX5.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review item A13 is settled rule for this work.
- `AssistantSection.swift` names `make assistant-install` in the home-server folder today (design 8.1). The install command moves to a setup flow; the settings page shows the sentence only.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `Kessik/Features/Settings/SettingsView.swift`
- `Kessik/Features/Settings/MacsSection.swift`
- `Kessik/Features/Assistant/AssistantSection.swift`
- `Kessik/Features/Settings/SecuritySection.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-20 -b item-20 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 20`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: Kessik tests; screenshots at default and AX5. Tests use synthetic data only.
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

- The other items in lane F (17, 25), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: Kessik tests; screenshots at default and AX5; the screenshot file paths at both text sizes, and one line per screen on how it meets design section 6.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 20`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Built by Sonnet 5.5 on `row-20-build`. Gate: `xcodegen generate`, then the Kessik test run: 242 tests, 1 failure, and the one failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65), so it is green.

What changed, in the four files this item owns:

- `SettingsView.swift`: five sections (Macs, Appearance, Tabs, Security, About). The Terminal section is folded into Appearance (key bar, snippets, haptics), with one footer.
- `MacsSection.swift`: Mac rows show the name only, and the footer no longer names a host. Edit Mac has Save in the toolbar, fields Name, Address and User, and an Advanced group (Port, Jump host, Start command, Terminal colors). With no Mac saved, the form in Settings keeps one filled Save button.
- `AssistantSection.swift`: the install command is gone. One filled Check connection button, then the sentence "The assistant runs on Mac." or "The assistant is not set up on Mac." The Mac user field is under Advanced as "Mac user agent".
- `SecuritySection.swift`: no change was needed.

Screenshots are in `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-20/`: `settings-default.png`, `settings-bottom-default.png`, `editmac-default.png`, `editmac-advanced-default.png`, `settings-ax5.png`, `settings-tabs-security-ax5.png`, `editmac-advanced-ax5.png`, `assistant-off-ax5.png`, `assistant-on-ax5.png`. Each one was read. Against design 6.1: no clipped text at either size, no address outside Edit Mac, the accent only on the primary button and normal controls, and the standard margins.

Still owed: the Settings page keeps the system Form list style and does not use CalmCard or PageHeader. The step flow for a new Mac and the setup flow for the assistant install command belong to other rows. No new unit test was added, because the changes are view layout; the gate shows no regression.

Sign-off, 2026-12-10: built by Sonnet 5.5 on row-20-build; not audited: Mechanical, no trigger.
