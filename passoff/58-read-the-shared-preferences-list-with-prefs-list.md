# 58. Read the shared preferences list with prefs-list

*Opened 2026-12-10, from Zach's answers to the open decisions of the overnight report (`/Users/zachshort/Developer/zach-short/kessik/docs/design/overnight-report-2026-12-10.md`, section 5, "Answers, 2026-12-10 12:00 EST").*

**Model: Mechanical (Sonnet 5.5); Deep review. Lane S. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 160.**

## Who you are and what to read first

You are the builder of item 58 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. Read the files named under "What is fixed" before you change anything.

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- No model ever approves a permission prompt.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

About me shows the preferences that may be shared with Claude. Today the phone reads them from an export file that a job can write, so a job could change what Zach sees. Home-server item 160 adds a `prefs-list` bridge verb that reads the library's origin/main. This item makes the phone use it.

## What is fixed

- `Bridge.Shared` and the preference list code are in `Kessik/Features/Assistant/AssistantModels.swift` (around line 199) and `BridgeLink.swift`.
- Item 160 defines the reply of `prefs-list`. Read its close-out for the exact JSON before you write the decoder.

## Do these, in order

1. Read item 160's close-out on the home-server board.
2. Call `prefs-list` where the phone reads the shared list today. Keep the `unreadable` state for a failed call.
3. Add a decode test with the reply shape from item 160.

## Ask before building

Nothing.

## Not in scope, whoever asks

The bridge verb itself (item 160).

## Hand back

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

Hand back: append a `## Close-out, <date>` section to this file (what changed and why, what is now fixed, what is left). Commit only your own files, by name.
