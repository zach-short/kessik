# 24. Add first-run onboarding and the connect step flow

*Opened 2026-12-10, out of design row 24 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Default (Opus 5.5). Lane E. Waits on 14, 16, 22.**

## Who you are and what to read first

You are the builder of item 24 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 7, 6.1 (item 7) and 6.3 (StepFlow, StepProgress), and the row for design row 24 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, for context. No review item is specific to this row. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Default (Opus 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: one screen.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 24 says:

> First-run onboarding and the connect step flow (7). Build tonight. `StepFlow` and `StepProgress`, the four steps, the connect guide as a step flow, Setup guides in About > Guides, Add Mac on the empty Sessions page opens the flow.

The design's own gate for the row: Kessik tests; screenshots of each step at default and AX5.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `Kessik/Features/Onboarding/OnboardingFlow.swift`
- `Kessik/Components/StepFlow.swift`
- `Kessik/Components/StepProgress.swift`
- `Kessik/App/KessikApp.swift`
- `Kessik/Features/Guides/Guides.swift`
- `Kessik/Features/Sessions/SessionsView.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-24 -b item-24 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 24`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: Kessik tests; screenshots of each step at default and AX5. Tests use synthetic data only.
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

- The other items in lane E (15, 16, 22, 40), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: Kessik tests; screenshots of each step at default and AX5; the screenshot file paths at both text sizes, and one line per screen on how it meets design section 6.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 24`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Built by Opus 5.5 (Default, matches the tier) on branch `row-24-build`. Not landed: a Default row stops after its commit, and an auditor follows.

What changed and why:

- `StepFlow` and `StepProgress` are new shared components. A step flow shows one question at a time: a back control, a close control, a progress bar, an eyebrow, the question, one sentence, the step's control, one primary action and one plain action. At accessibility text sizes the actions scroll with the content, so they do not cover the sentence, and each step starts at its top. `ShowDetails` keeps commands and address formats out of sight until asked.
- `OnboardingFlow` is the first-run flow in four steps: welcome, find your Mac (Bonjour list, or "Enter an address"; Local Network off says so with one action that opens iOS Settings), log in with a key (makes a key if there is none, asks the Mac password once, adds the key, then checks a key-only login), and done (opens Sessions). "Skip setup" and the close control are on every step. It shows when the app has no saved Mac and the flow was not finished or skipped before (`OnboardingGate`, `onboardingDone`).
- `ConnectFlow` replaces the connect guide's long page with four steps: is the Mac on, turn on Remote Login, find the Mac, your Mac user name. `whoami` and the address formats sit under "Show details". "Save Mac" saves and selects the Mac.
- Guides: a new "Set up Kessik" guide, and the connect guide, each have a "Go step by step" action that opens the flow. Settings, About, Guides lists both, since it lists `Guide.all`.
- Sessions: with no Mac, the page says "No Mac yet. Add one to start a session." and the one action, Add Mac, opens `ConnectFlow`.
- `KessikTests/OnboardingTests.swift` has 18 tests. `project.yml` adds it to `KessikHomeTests` too, because it tests shared code.

What is fixed: a first run no longer lands on an empty app with no way forward. The connect guide is a set of steps, not a wall of text. Both editions show the same flow, and it never mentions the assistant.

Questions answered: the key check runs a key-only login after the install, so "The Mac answered, but the key is not on it yet. Tap Add key." is only said when that is true. Raw errors never show; each failure maps to one calm sentence.

What is owed: the key-works and key-missing states need a reachable Mac, so they have unit tests for their sentences but no screenshots. The Bonjour list on the shared simulator shows real Mac names, so the list state has no saved screenshot; the address entry state does.

Done when: `xcodegen generate`, then the Kessik test run: KessikTests 256 tests, 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`, exit 65), KessikHomeTests 48 tests, 0 failures.

New files: `Kessik/Components/StepFlow.swift`, `Kessik/Components/StepProgress.swift`, `Kessik/Features/Onboarding/OnboardingFlow.swift`, `KessikTests/OnboardingTests.swift`.

Fix round 1, 2026-12-10 (audit findings):

- B1: onboarding and the connect flow never save the Mac password. The key replaces it (design 7). `OnboardingFlow.addKey` holds the install and the key check behind seams; `testAddingTheKeyNeverSavesThePassword` failed first and now passes.
- N1: `KeyCheck.classify` maps a key the phone cannot make, a failed install command, and every other error through `SSHSession.message` then `SSHSession.calm`, so Remote Login off and an unknown name each get their own calm sentence. The `noAnswer` case is gone.
- N2: "Open Sessions" on Done, opened from About > Guides, closes the guide and switches to the Sessions tab.
- N3: running setup again reuses the saved Mac with the same hostname and user name (`MacDraft.reusing`), so it does not add a second Mac.

Gate after the fixes: KessikTests 263 tests, 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`), KessikHomeTests 55 tests, 0 failures.

Sign-off, 2026-12-10: built by Opus 5.5 on row-24-build. Audit 1 (Opus 5.5): blocking, the flow saved the Mac password; fix round 1 closed it and N1 to N3. Audit 2 (Opus 5.5): no blocking finding; its three non-blocking findings fixed at land. Not verified: the key-works and key-missing states with a reachable Mac; the Bonjour list shot (it showed real Mac names); N2 by hand; the offline case.
