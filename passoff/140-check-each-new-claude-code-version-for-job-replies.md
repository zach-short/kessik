# 140. Check each new Claude Code version for job replies, and close the item 113 gate gaps

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-11 by the Kessik coordinator session, from the Deep review 3 findings of item 113.*

**Model: Default (Opus 5.5); Deep review. Lane CF. Waits on nothing.**

## Why this exists

Item 113 sends a reply to a job only on a Claude Code version whose key table was checked (P11). Claude Code updates about once a day, and each new version turns replies off until a person runs P11 and adds it to the list in `Kessik/Features/Assistant/JobReply.swift` and `scripts/job-reply/job-reply.pl`.

## What is fixed

1. A script, `scripts/job-reply/p11.sh`, runs the P11 pass on the installed version in a scratch clone of `~/Developer/sandbox/kessik-test` with the haiku model, saves the screens as fixtures, and prints whether the key table matches the last listed version. It never adds a version by itself: a match prints the one-line change for a person or a reviewed row to make.
2. The gate gaps from item 113 Deep review 3: a case for a version with extra text (N2), a case for a screen change above the box after the clear (N3), script cases for leading white space and a non-ASCII digit (N4), and the Swift leading-character check on the first code point (N1). Each with a mutant that the gate catches.

## Files it owns

Kessik/Features/Assistant/JobReply.swift, KessikTests/JobReplyTests.swift, scripts/job-reply/, scripts/check-job-reply.sh

## Hand back

The four Kessik gates as in item 135, plus `scripts/check-job-reply.sh`. Append a close-out section and commit your files by name.

## Close-out, 2026-12-16

Builder: Opus 5.5, branch `row-140-build`. Deep review owed.

### Measured first

- Installed Claude Code: 2.1.348. The lists held 2.1.341, 2.1.345 and 2.1.346, so replies were off on the owner's phone for every job on 2.1.347 and 2.1.348.
- A second cause, found by the live run: from 2.1.347, `~/.local/share/claude/versions/2.1.348` is a link to `versions/bundles/2.1.348@<build>/claude.app/Contents/MacOS/claude`, and lsof names the bundle. The script's identity step read the whole path as the version, so listing 2.1.348 alone would still have given `not-sent identity`, and the sheet's line would have named the bundle path. Seen live: lsof on the pane process printed `n.../versions/bundles/2.1.348@bfb4dc495c2b.be19dcf9/claude.app/Contents/MacOS/claude`.

### What changed

- `JobReply.versionPathPattern` and `JobReply.version(fromPath:)`: the version is read from the plain version file (2.1.346 and before) or from exactly `bundles/<V>@<hex>.<hex>/claude.app/Contents/MacOS/claude`. Anything else, a longer name or another file in the bundle included, is no version. The script uses the same pattern (`$VERPATH`, generated from the Swift), then the exact list lookup. `paneRead` reads the version line through it.
- `scripts/job-reply/p11.sh`: the P11 key table on the installed version. Scratch clone of `~/Developer/sandbox/kessik-test`, haiku, manual mode, `--setting-sources project,local --strict-mcp-config` and a cleared environment (no user hooks, MCP servers or the time tracker), its own tmux socket, a fresh job per key. Claude Code's folder trust question opens on "No, exit"; the script picks "Yes, I trust this folder" only when the question names the scratch clone. It saves each before and after screen as fixtures, reads the table with `p11-table.pl`, compares it with the table of the last listed version, requires every dialog screen to read `unknown`, the idle screen after a dialog turn to read `idle-empty`, the probe file to exist exactly when the screen says the command ran, and a live send through a scratch copy of the script that allows the version. It removes the tmux server and the clone. It never edits the list: a match prints the change.
- `scripts/job-reply/p11-table.pl` and `scripts/job-reply/tables/`: the key table read from saved screens. It reads the 2.1.341 and 2.1.346 screens as exactly the tables item 113 wrote down (22 cells each; 2.1.346 has no saved after screen for ask and Enter, so that cell is marked `recorded` from the written record). `check-job-reply.sh` step 4 holds each table to its screens.
- N1: the Swift leading-character check and the `@` check read Unicode scalars, as the script reads code points. Test `testTheLeadingCharacterIsReadOnTheFirstScalarAsTheScriptReadsIt`; cross-check scenario `text-slash-combining`.
- N2: scenarios `version-with-suffix` (2.1.346-beta), `version-longer-number` (2.1.3460), and for the bundle layout `version-bundle-346` (sent), `version-bundle-not-allowed`, `version-bundle-other-file`, `version-bundle-longer-name`.
- N3: scenario `clear-then-above-changed`: the clear leaves the box empty but a new line shows above it; expected `text-left clear`, not `cleared`.
- N4: scenarios `text-leading-space`, `text-leading-nbsp`, `text-arabic-digit`, `text-fullwidth-digit`, each `not-sent text` with no key.

### Mutants (each passes main's gate, exit 0, and fails this gate, exit 1)

- N2 prefix match of the version: fails `version-with-suffix`, `version-longer-number`.
- N3 `still_above` dropped from the clear loop: fails `clear-then-above-changed` (said `cleared`).
- N4 `^\s` rule dropped: fails `text-leading-space`, `text-leading-nbsp`. `^\s` as `^ `: fails `text-leading-nbsp`. `\p{Nd}` as `[0-9]`: fails `text-arabic-digit`, `text-fullwidth-digit`.
- Bundle rule without `\z`: fails `version-bundle-other-file`, `version-with-suffix`. Version taken as any number in the path: fails three. Main's script: fails `version-bundle-346`.
- N1 Swift, main's grapheme checks: 6 failures in the new test (exit 65).
- `p11-table.pl` without the Interrupted rule: perm d4 reads `other` for 2.1.341 and 2.1.346, so step 4 fails.

### P11 on 2.1.348

Run 3 (261 s of probes): key table 22 of 22 cells match 2.1.346; dialog screens 35 of 35 read `unknown`; idle screen `idle-empty`; live send `sent 81` (81 ms from the read to the Enter, inside the 150 ms deadline; item 113 saw 18 to 24 ms). Runs 1 and 2 found the folder trust default and the blinking tool bullet that kept the permission dialog from settling; both are handled in the script. The 2.1.348 version is added in a separate final commit, with the 45 screens and the table as evidence.

### Gates

`xcodegen generate`; `scripts/check-public.sh` clean (generic half only); Kessik Home 577 tests, 0 failures, 1 skipped; Kessik build succeeded; `git diff --check` clean; `scripts/check-job-reply.sh` pass.

### Left

- Each new version still needs `p11.sh` and a reviewed commit to list it. Running it on a schedule, or listing on a match without a person, is a board decision.
- N5 (the sheet reads the active pane, the script needs one pane) stays open.
- The trust answer for each scratch clone path is kept by Claude Code in its own config.
- The bundle layout is not seen on the phone; the version line is checked by test only.

### Fix round after the Deep review, 2026-12-16

- F1: `JobReply.paneRead` no longer trims the version path, so "2.1.346 " and "2.1.346" plus a zero-width space read as no version on the phone, as in the script. Test `testThePaneReadDoesNotTrimTheVersionPath`; with the 18fce3b trim restored it fails 4 times (exit 65).
- F2: scenario `version-outside-folder` (a listed 2.1.346 outside the versions folder, expected `not-sent identity`). A mutant that accepts any `/versions/` path passes the gate at 18fce3b (exit 0) and fails it now on that scenario (exit 1).
- Gates at 1ff01be: `scripts/check-job-reply.sh` pass (230 screens, 36 scenarios, 3 tables); Kessik Home 578 tests, 0 failures, 1 skipped; Kessik build succeeded; check-public clean; `git diff --check` clean.

Sign-off, 2026-12-16. Builder: Opus 5.5 (Default, board tier), effort medium, branch row-140-build, one resume after the turn limit. Deep review: Fable 5.2, effort high, at 18fce3b: non-blocking (F1 trim parity and F2 folder-check scenario fixed in 1ff01be; F3 build-hash pattern breadth, F4 81 ms of 150 ms with one sample, F5 p11.sh substring clone check left open). 55 adversarial paths refused; seven reviewer mutants each pass main's gate and fail this branch's. 18fce3b lists 2.1.348 from a P11 match (22/22 cells, 35/35 dialogs, live send 81 ms). test-weakening.py: none.
