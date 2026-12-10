# 22. Split Kessik and Kessik Home and add the public build check

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 22 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Default (Opus 5.5). Lane E. Waits on 15.**

## Who you are and what to read first

You are the builder of item 22 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 8.1, and the row for design row 22 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, for context. No review item is specific to this row. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Default (Opus 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 22 says:

> Two editions and the public build check (8.1). Build tonight. `project.yml` gets the "Kessik" and "Kessik Home" targets or configurations with `KESSIK_HOME` and the source exclusion; `./scripts/kessik phone` builds Kessik Home; `archive` builds Kessik and runs `scripts/check-public.sh`; RootView shows the Assistant tab only under the flag.

The design's own gate for the row: both flavors build; Kessik tests; `check-public.sh` passes on the public build and fails on a planted string.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Bundle ids are `<prefix>.kessik` and `<prefix>.kessik.home`, where `<prefix>` comes from `Config/Local.xcconfig` (git-ignored). Do not commit a real prefix: the tracked default stays `com.example.kessik`.
- Kessik Home is never uploaded to App Store Connect or TestFlight (design 8.1).
- `check-public.sh` reads personal words from a git-ignored `Config/personal-words.txt`. Commit only the generic patterns.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `project.yml`
- `Config/Base.xcconfig`
- `Config/Home.xcconfig`
- `Config/Local.xcconfig.example`
- `scripts/kessik`
- `scripts/archive.sh`
- `scripts/check-public.sh`
- `Kessik/App/RootView.swift`
- `Kessik/App/KessikApp.swift`
- `KessikTests/EditionTests.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-22 -b item-22 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 22`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: both flavors build; Kessik tests; `check-public.sh` passes on the public build and fails on a planted string. Tests use synthetic data only.
6. Run the gate commands in the hand-back until they are green.
7. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- Kessik gate: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`. It is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (xcodebuild then exits 65). Any other failure is red.
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- The other items in lane E (15, 16, 24, 40), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: both flavors build; Kessik tests; `check-public.sh` passes on the public build and fails on a planted string.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 22`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Built by Opus 5.5 (Default, matches the tier) on branch `row-22-build`. Not landed: a Default row stops after its commit, and an auditor follows.

What changed and why:

- `project.yml` makes two app targets from one codebase (design 8.1). `Kessik`, the public edition, leaves `Kessik/Features/Assistant` out of its sources. `KessikHome` compiles everything, with `Config/Home.xcconfig` (new) setting `KESSIK_HOME`, the bundle id `$(SSHTERM_BUNDLE_ID).home` and the name "Kessik Home". Its module is `KessikHome`, because two app targets that both emit `Kessik.swiftmodule` collide in the products folder.
- Tests: `KessikTests` (hosted by Kessik) runs the shared tests. `KessikHomeTests` (hosted by Kessik Home, with `-module-alias Kessik=KessikHome`) runs `AssistantTests`, `DetachedStartTests` and `EditionTests`. The `Kessik` scheme tests both bundles, so the gate command is unchanged and every test still runs. A new test file that uses Assistant code must go in the `KessikHomeTests` includes and the `KessikTests` excludes in `project.yml`.
- A second scheme, `Kessik Home`, builds and tests the personal edition. `./scripts/kessik phone` now builds that scheme and installs `KessikHome.app`.
- `RootView.swift` adds `Edition` and compiles the `assistant` tab case, its page, its switch handler and its preview environment only under `KESSIK_HOME`. `KessikApp.swift` creates and injects `AssistantLink` only under the flag.
- `scripts/check-public.sh` (new) scans the public sources (Kessik/ without Features/Assistant, RemoteWire, release-notes.json) and, with `--app`, the strings of every file in a built public app (not Frameworks, fonts or raster images). Deny list: `/Users/<name>` (placeholders such as `/Users/me` pass), `home-agent`, `home-server`, `job-event`, a `ts.net` name other than the documented `tailnet` and `tailnet-name` examples, the type names of Kessik Home code, and the words in the git-ignored `Config/personal-words.txt`. `--self-test` plants four strings in a synthetic copy and proves each makes it exit 1. `--wide` also reports the tests and scripts.
- `scripts/archive.sh` archives only the public scheme, refuses a `.home` bundle id, runs the self test and both scans, forces the export destination to a local `.ipa`, and uploads nothing (`--upload` now exits 2). `--check-only` (also `./scripts/kessik check`) builds Kessik Release for the simulator unsigned and runs the same checks. Every build maps the checkout path to `/kessik` (`-file-prefix-map`), because before this the binary held the full home folder path, with the user name, more than 300 times.

Gate results:

- `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`: exit 65. KessikTests: 225 tests, 1 failure, `ImageUploadTests.testOtherImagesBecomeJPEG` (the known one). KessikHomeTests: 30 tests, 0 failures. Green.
- Both editions build: `xcodebuild build -scheme Kessik` and `-scheme 'Kessik Home'` for the simulator, BUILD SUCCEEDED. Bundle ids `com.example.kessik` and `com.example.kessik.home` in this worktree (no Local.xcconfig).
- `scripts/archive.sh --check-only`: passed; the built public app scans clean.
- Planted string: with `Kessik/App/Planted.swift` holding a used `studio.tail9f2c.ts.net`, check-public exits 1 with one source hit and two binary hits. The plant is removed, and the rebuilt app scans clean.

Still owed:

- `.gitignore` needs the line `Config/personal-words.txt` (not a file this row owns). Until then check-public refuses to run if that file exists, so the words cannot be committed by mistake.
- Settings still lists an "Assistant" row in the public edition. `SettingsView.swift` (row 20) must put that `NavigationLink` under `#if KESSIK_HOME`; until then a placeholder `AssistantSection` at the end of RootView.swift shows an empty page. Remove the placeholder in the same change.
- With the personal word list of tonight, the public sources still hit in `Kessik/Models/SSHLine.swift:3` and `Kessik/SSH/MacFinder.swift:13` (row 23). The other strings named tonight are in Kessik Home only code or in tests and scripts, out of the public build.
- Zach: create the App IDs `<prefix>.kessik` (with an App Store Connect record) and `<prefix>.kessik.home` (development only, no record). The next `./scripts/kessik phone` installs Kessik Home as a new app next to the old install, so its saved Macs and keys start empty.

### Fix round 1, 2026-12-10 (after the Opus audit)

- B1: personal words no longer fail open. `--require-words` exits 2 on a missing, empty or unreadable words file; the file is read with `cat` into a variable, so a read failure stops the run. Every real archive passes `--require-words`. `--check-only` without a words file skips that half and says so three times (before the build, in the build phase, at the end). `.gitignore` now holds `Config/personal-words.txt`.
- N2: in `--app` mode an unreadable file, an empty app folder, or a missing or unreadable `CFBundleExecutable` exits 2.
- N3: words match as case-insensitive substrings, so "zach" catches "zachs-mini.local". The first run found one more comment, `Kessik/SSH/MacFinder.swift:99`, now generic.
- N4: the Kessik target's Release settings carry `-file-prefix-map $(SRCROOT)=/kessik` (Swift and C). A run-script phase on the Kessik target runs `check-public.sh --build-phase`: in Release it scans the built app with the words required; in Debug and in the test gate it runs the self test and the generic source scan. Measured: 1 s in Debug, 2 s in Release with a clean app. Swift packages do not read target settings, so a Release build made outside `scripts/archive.sh` still holds package source paths under the home folder, and the phase then fails it (safe). Archive through `scripts/archive.sh`.
- N5: a short string can be stored inside the code instead of in the string table, so the binary scan can miss it. The source scan reads the public sources directly and covers that case.
- N6: the Assistant row in Settings is under `#if KESSIK_HOME`; the placeholder `AssistantSection` is gone.
- Comment edits: `SSHLine.swift:3` and `MacFinder.swift:13, 15, 99` use generic names.
- Found while testing: bash 3.2 crashed (exit 133) on the very long string lines of an unmapped Release binary. The scan now reads only short `grep -o` output.
- Self test: 13 cases. The same cases run against the first version of the script fail 6 times (compound word, unreadable words file, clean copy and clean app under `--require-words`, empty app, unreadable app file), and that version gave exit 0 with an empty or missing words file.
- Gates: `xcodebuild test -scheme Kessik` exit 65, 225 tests with 1 failure (`testOtherImagesBecomeJPEG`) and 30 tests with 0 failures; the build phase passed inside it. `Kessik Home` builds. `scripts/archive.sh --check-only` with a temporary words file (tonight's words plus a synthetic one) passed; with a planted `plantedpersons-mini.local` it refused, and the Release build phase failed with source and binary hits. The plant and the words file are deleted.

### Fixes at land, 2026-12-10 (audit 2, N7 to N10)

- N7: a leading UTF-8 byte order mark in the words file is dropped. A words file with NUL bytes (UTF-16) or bytes that are not UTF-8 exits 2.
- N8: a symlink inside the app bundle or inside the public source folders exits 2, because `find -type f` would skip it.
- N9: the app scan reads strings of 4 characters, or of the shortest personal word if that is shorter.
- N10: Frameworks/ is scanned too (the clean Release app still scans in about 1.6 s). Fonts and raster images (png, jpg) are still skipped, in the app and in the sources: they hold compressed glyph or pixel data, which cannot carry readable text, and their bytes make chance matches (a font held "ZACh"). Any other public source file that grep calls binary, such as a UTF-16 Swift file, exits 2 instead of being skipped.
- Self test: 21 cases. The 8 new cases all fail against the round 1 script.

Sign-off, 2026-12-10: built by Opus 5.5 on row-22-build. Audited by Opus 5.5 twice: audit 1 blocking (the words half failed open), fixed in round 1; audit 2 no blocking finding. N7 to N10 of audit 2 fixed at land with no further audit. Files changed outside the row's list, accepted by the orchestrator in round 1: .gitignore, Kessik/Features/Settings/SettingsView.swift, Kessik/Models/SSHLine.swift, Kessik/SSH/MacFinder.swift (comments only). Store builds must go through scripts/archive.sh. Zach creates the bundle ids com.zachshort.kessik and com.zachshort.kessik.home and the Config/personal-words.txt file.
