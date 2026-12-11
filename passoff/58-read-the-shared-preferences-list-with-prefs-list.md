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

## Close-out, 2026-12-10

What changed:

- `BridgeLink.preferences()` now calls the bridge verb `prefs-list` (home-server item 160, 5524608) and decodes `{"ok": true, "commit", "items": [{"id", "text"}]}`. The old read of the export file is no longer called. A refusal, a bad reply or a missing bridge throws, so About me shows its existing note (the `unreadable` state is kept). A reply with a bad id, a duplicate id or a text that is not one clean line reads as `.unreadable`.
- `prefs-list` has no payload, so the call is built with `Bridge.command("prefs-list")` in `BridgeLink.swift` (new `Bridge.PrefsList`, `Bridge.prefsListLine`, `Bridge.checkedPreferences`). This avoids editing `AssistantModels.swift`, which item 105 owns.
- Item 160 made `prefs-del` need `{id, text}`. `PreferenceBridge.unshare` now takes the `Preference`, and `BridgeLink.unshare` sends both. `FactsView.swift` passes the preference. Without this, every unshare would be refused.
- Tests: two new decode tests in `KessikTests/BridgeTests.swift` (the item 160 reply shape, refusal, bad shapes, the command line). The fake bridge follows the new `unshare` signature.

What is left:

- `Bridge.preferencesFile`, `Bridge.readPreferencesCommand` and `Bridge.parsePreferences` in `AssistantModels.swift` are now unused by the app (one old test still uses `parsePreferences`). Remove them after item 105 lands, in a small follow-up.
- Zach must run `make bridge-install` on the Mac and check `~/Services/home-bridge/bin/bridge prefs-list` (home-server item 160 step) before the phone can read a list.

## Sign-off, 2026-12-10

Builder Sonnet 5.5, branch `row-58-build`, one fix round (audit N1). Deep review by Fable 5.2 on `row-58-audit`: non-blocking; the request lines checked against the bridge's own parsing with 21 hostile texts, stale lists refused, bad replies never partial, no logging of preference text. Fix round: the delete line and the list check are pure functions with tests; both audit mutations now fail a test. Gates after the fix: Kessik exit 65 with only the known image test, Kessik Home exit 0, check-public clean. Landed on main by merge.

Findings, open: N2 (`commit` optional survives a mutation; unused), N3 (a hand-edited line with edge spaces makes the list unreadable), N4 (the list read fetches GitHub under a 20 s SSH limit, which can drop the shared connection), N5 (a malformed reply shows a connection message), N6 (CRLF files list but refuse every delete). The unused `preferencesFile`, `readPreferencesCommand` and `parsePreferences` in `AssistantModels.swift` can go after item 105 lands.
