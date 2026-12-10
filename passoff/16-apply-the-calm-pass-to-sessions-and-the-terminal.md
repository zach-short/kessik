# 16. Apply the calm pass to Sessions and the terminal

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 16 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Mechanical (Sonnet 5.5). Lane E. Waits on 14, 15.**

## Who you are and what to read first

You are the builder of item 16 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 6.1 and 6.2 (Sessions, Mac menu and Terminal rows), and the row for design row 16 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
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

Design row 16 says:

> Sessions and terminal calm pass. Apply the specs in 6.2 for Sessions, the Mac menu and the terminal states; remove addresses and raw errors.

The design's own gate for the row: Kessik tests; screenshots of sessions-login, sessions-offline, terminal-password and terminal-error at default and AX5 with no clipped label.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review item A13 is settled rule for this work.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `Kessik/Features/Sessions/SessionsView.swift`
- `Kessik/Features/Sessions/MacMenu.swift`
- `Kessik/Features/Sessions/TailscaleOffer.swift`
- `Kessik/Features/Sessions/QuickConnectSheet.swift`
- `Kessik/Features/Terminal/TerminalScreen.swift`
- `Kessik/SSH/SSHSession.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-16 -b item-16 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 16`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: Kessik tests; screenshots of sessions-login, sessions-offline, terminal-password and terminal-error at default and AX5 with no clipped label. Tests use synthetic data only.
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

- The other items in lane E (15, 22, 24, 40), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: Kessik tests; screenshots of sessions-login, sessions-offline, terminal-password and terminal-error at default and AX5 with no clipped label; the screenshot file paths at both text sizes, and one line per screen on how it meets design section 6.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 16`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Done. Built by Sonnet 5.5 on branch `row-16-build`.

What changed and why (design 6.2, rows Sessions, Mac menu, Terminal):

- Sessions page: `PageHeader` with the one connection sentence (shared `ConnectionState`), no navigation title, no status dot. Logged out shows one card: password, one filled button ("Connect", or "Try again" after a failure) and a plain "Connection help". The address row and the raw error are gone. With no Mac saved, the sentence is "No Mac yet. Add one to start a session." and the card has "Add Mac" (opens Settings) and "Connection help".
- Connected: one sessions card (header row, session rows, one filled "New Claude session" button) and a snippets card. The header sentence is one state at a time: loading, tmux missing ("Mac needs one more tool." with a "Show how" sheet), list error ("Could not list sessions. Pull to try again."), empty, or "N sessions on Mac." The "attached" capsule is plain text now.
- `ListRow(monoSubtitle:)` callers: both keep the mono style under design 6.3. The snippet subtitle is a command and the session subtitle is a path. No address uses mono any more.
- Mac menu: now an ellipsis button; "Use another Mac" replaces "Connect to another host"; "Open a shell" sits under its own divider. `QuickConnectSheet` is a `SheetScaffold` titled "Use another Mac".
- Terminal: title "Mac" (no address), subtitle sentence per state, no status dot, Tools menu only when connected, password card without user name, "Remember" switch, "Connecting to Mac..." without the address, error card with one sentence, filled "Try again"/"Reconnect" and plain "Enter password"/"Close". Cards scroll, so nothing clips at AX5.
- `SSHSession.calm(_:host:)` (new, in `SSHSession.swift`) replaces the hostname and address with "Mac" and a raw "Connection failed: ..." tail with "Could not connect to Mac." `SSHSession.message` is unchanged, so the other pages keep working.
- `TailscaleOffer`: copy holds no hostname or address, uses `CalmCard` and one filled button.
- Test file added: `KessikTests/CalmSessionsTests.swift` (6 tests, synthetic hosts).

Gate: `xcodegen generate`, then `xcodebuild test`: "Executed 253 tests, with 1 failure", the only failure `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

Screenshots, `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-16/` (each as `<screen>-default.png` and `<screen>-ax5.png`): sessions-login, sessions-offline, terminal-password, terminal-error. Each meets 6.1: one sentence for the state, one filled button, no address or raw error, no clipped label. At AX5 the Sessions "Connection help" button sits under the floating tab bar until the page scrolls.

Still owed:
- Design 6.2 moves the Tailscale offer to Settings, the Connect guide to a step flow and Add Mac to a step flow. Settings and the guide are other rows' files. The offer stays on Sessions until row 20 lands.
- The connected Sessions page (cards, snippets, tmux sheet) could not be screenshotted: no Mac answers on the simulator. It compiles and follows the source spec.
- Remote, Assistant and others still call `SSHSession.message` and show hostnames. Their rows can switch to `calm`.

### Fix round 1 (audit)

- `SSHSession.calm` now also replaces the jump host's hostname, login and address forms with "the jump host" (longest first). Four new tests in `CalmSessionsTests` cover a jump timeout, a Mac hop through a jump host, a jump host-key mismatch and a jump refused login.
- The "Remember" switch is tinted neutral, so the filled button is the only accent.
- Open until the Tailscale offer moves to Settings (row 20): while the offer shows on Sessions, the page has two filled buttons (the offer's and "New Claude session").

### Fix round 2 (audit)

- `calm` now finds "Connection failed:" anywhere in the text, keeps the hop prefix and replaces the raw tail with one sentence ("Could not connect to the jump host." or "... to Mac."). Names are replaced through placeholders first and labels go in last, so a hostname such as "host" cannot garble a label.
- Owed, outside this row's clauses: `TerminalScreen.swift` Tools alerts (upload, port forward) still show a raw `\(error)` fallback. A later row should route them through `calm`.

Sign-off, 2026-12-10: built by Sonnet 5.5 on row-16-build. Audited by Opus 5.5 three times: audit 1 blocking (jump host names), fixed in round 1; audit 2 blocking (raw error tail after a hop prefix), fixed in round 2; audit 3 clean. Open, non-blocking: garbled wording when a hostname is a common word such as "host" or "Mac" (no name shown); testAHostnameThatIsACommonWordDoesNotGarbleTheLabels also passes on the old code; two filled buttons while the Tailscale offer shows (until it moves to Settings). Owed to later rows: FolderPicker.swift:112 shows SSHSession.message without calm (hostname and raw text in the New session sheet); raw error text in the terminal Tools alerts (TerminalScreen.swift:241, :259, :285).
