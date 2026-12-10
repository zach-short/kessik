# 25. Add tab setup flows for Remote, Assistant and Tailscale

*Opened 2026-12-10, out of design row 25 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Default (Opus 5.5). Lane F. Waits on 17, 20, 24.**

## Who you are and what to read first

You are the builder of item 25 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 7 and 6.1 (item 7), and the row for design row 25 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, for context. No review item is specific to this row. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Default (Opus 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: one screen each.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 25 says:

> Tab setup flows for Remote, Assistant and Tailscale, each with a live check. Board row.

The design's own gate for the row: Kessik tests, screenshots.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- The Assistant setup flow exists in Kessik Home only (design 7).
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `Kessik/Features/Onboarding/RemoteSetup.swift`
- `Kessik/Features/Onboarding/AssistantSetup.swift`
- `Kessik/Features/Onboarding/TailscaleSetup.swift`
- `Kessik/Features/Settings/SettingsView.swift`
- `Kessik/Features/Remote/RemoteView.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-25 -b item-25 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 25`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: Kessik tests, screenshots. Tests use synthetic data only.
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

- The other items in lane F (17, 20), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: Kessik tests, screenshots; the screenshot file paths at both text sizes, and one line per screen on how it meets design section 6.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 25`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Done 2026-12-10 by Opus 5.5 on branch `row-25-build`. Not yet audited (Default row: an auditor follows).

What changed and why (design 7, 6.1 item 7):

- Three setup flows on the item 24 `StepFlow`, each with a live check that names the one missing part in one calm sentence (no raw error, hostname or address):
  - Remote (`RemoteSetup.swift`): install Kessik Remote (the build command under "Show details"), allow it under Accessibility (a SwiftUI drawing of that System Settings page, read by VoiceOver as one sentence), then a check through the Sessions login and `RemoteLink`. `RemoteCheck` names: no Mac, needs a login, not installed, not running, refused, needs Accessibility, works. A passed check offers "Turn on Remote".
  - Assistant (`AssistantSetup.swift`, Kessik Home only, the whole file is inside `#if KESSIK_HOME`): what the Mac needs (assistant, its own user with this phone's key, the local model), the assistant user name, then a ping and a health call. `AssistantCheck` names: no Mac, user refused (key missing), not installed, model not ready, works. A passed check offers "Turn on Assistant".
  - Tailscale (`TailscaleSetup.swift`): put the Mac on Tailscale, put this phone on Tailscale, then a check that logs in, reads the Mac's Tailscale address and tries it from the phone. `TailscaleCheck` names: no Mac, needs a login, Mac not on Tailscale, phone does not reach it, ready (offers "Use the Tailscale address"), already works. Switching copies the host key trust only.
- Entry points: Settings > Tabs (Remote and Assistant screens get a "Set up" row; a new "Use away from home" row), About > Guides (a "Set up" section with the flows of this edition), and the Remote tab: "Remote is not set up on this Mac yet." with Set up when Kessik Remote was never opened, and a plain Set up button while the Mac ignores the remote (Accessibility off).
- The Remote section footer no longer shows the `scripts/kessik remote` command; it moved into the flow.
- No flow asks for or saves a password. Nothing that ships off is turned on: a tab turns on only when the person taps the button after a passed check.

New files: `Kessik/Features/Onboarding/RemoteSetup.swift`, `Kessik/Features/Onboarding/AssistantSetup.swift`, `Kessik/Features/Onboarding/TailscaleSetup.swift`, `KessikTests/SetupFlowTests.swift`.

Files outside "Files it owns": `KessikTests/SetupFlowTests.swift` (new, the tests step 5 asks for) and `project.yml` (one line: `SetupFlowTests.swift` in the `KessikHomeTests` includes, so the Assistant tests run; the same pattern item 24 used for `OnboardingTests.swift`).

Gate: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`: exit 65. KessikTests: "Executed 275 tests, with 1 failure"; the one failure is `ImageUploadTests.testOtherImagesBecomeJPEG`. KessikHomeTests: "Executed 70 tests, with 0 failures". The public build phase printed "check-public: clean". Green. SetupFlowTests: 9 tests in KessikTests, 12 in KessikHomeTests.

Design gate, screenshots (iPhone 17, iOS 27.2, dark, Kessik Home, no Mac saved), in `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-25/`:

- `settings-default.png`, `settings-ax5.png`: Tabs rows without icons, one footer sentence, text wraps at AX5.
- `remote-setup-1-default.png`, `remote-setup-2-default.png`, `remote-setup-2-ax5.png`, `remote-setup-3-default.png`, `remote-setup-3-ax5.png`: one question per step, one filled button, the picture stays whole at AX5, the check shows one sentence ("No Mac yet...").
- `tailscale-setup-1-default.png`, `tailscale-setup-1-ax5.png`: one question, details folded, wraps at AX5.
- `assistant-setup-1-default.png`, `assistant-setup-1-ax5.png`, `assistant-setup-3-default.png`, `assistant-setup-3-ax5.png`: card of three rows, check result as one sentence.
- No hostname, IP address or private name on any screen. The accent is on the primary button and the selected tab only (Guides icons follow the existing rows).

Still owed:

- The Remote tab "Set up" states and every check result other than "No Mac yet" need a reachable Mac; they were checked by unit tests only, not on screen.
- The Assistant tab's own empty state ("Set up") lives in `AssistantView.swift`, which this item does not own. Settings and Guides reach the flow today.
- Step 1 of the Remote flow should link to the Kessik Remote download page once item 29 publishes it.
- The Tailscale offer card on Sessions still copies a saved password to the new address; this flow does not. Design 6.2 moves that card to Settings in another row.

Sign-off, 2026-12-10: built by Opus 5.5 on row-25-build. Audit (Opus 5.5): clean; five non-blocking findings fixed at land. Accepted extra files: KessikTests/SetupFlowTests.swift and one project.yml line. Not verified: check results with a reachable Mac; the Remote tab Set up states on screen.
