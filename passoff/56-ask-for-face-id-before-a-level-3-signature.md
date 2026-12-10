# 56. Ask for Face ID before a level 3 signature

*Opened 2026-12-10, from Zach's answers to the open decisions of the overnight report (`/Users/zachshort/Developer/zach-short/kessik/docs/design/overnight-report-2026-12-10.md`, section 5, "Answers, 2026-12-10 12:00 EST").*

**Model: Default (Opus 5.5); Deep review. Lane Q. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 56 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. Read the files named under "What is fixed" before you change anything.

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- No model ever approves a permission prompt.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

Today a level 3 action (the highest level the phone signs with the tap key) signs with no prompt while the phone is unlocked. Zach chose decision 10: level 3 signs only after Face ID. A phone left unlocked on a table must not approve a level 3 action.

## What is fixed

- `Approval.Use` in `Kessik/Features/Assistant/AssistantModels.swift` (around line 310) has two keys: `tap` signs level 3 with one tap; `biometric` asks for Face ID and signs levels 3 and 4. `Approval.biometricLevel` is 4, and the key choice (around line 336) is `max(floor, level, signedLevel) >= biometricLevel ? .biometric : .tap`.
- The Mac checks signatures in `/Users/zachshort/Developer/home-server/bridge/signature.py` against the keys in `/Users/zachshort/Developer/zach-short/library/approval-keys.txt`. Read which key it accepts for level 3 before you change the phone; if level 3 accepts only the tap key, the bridge needs the same change (say so in the close-out; it is a home-server row, not this one).
- Levels 1 and 2 stay as they are.

## Do these, in order

1. Read `Approval` and its tests in `KessikTests/BridgeTests.swift`, then `bridge/signature.py` on the Mac, to learn which key each level accepts there.
2. Make level 3 use the Face ID path. The simplest correct change is to set the level where Face ID starts to 3; check every caller of `biometricLevel` first, because a value used for display or for a floor may need its own name.
3. Keep the tap key for anything below level 3. Do not remove it.
4. Add tests: level 3 picks the biometric key; levels 1 and 2 do not; a kind whose floor is 4 still picks the biometric key.

## Ask before building

Nothing. Zach answered: Face ID for level 3.

## Not in scope, whoever asks

The bridge's signature check (a home-server row if it must change). Any new level. The sudo broker (row 36).

## Hand back

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails. Zach checks on the phone: a level 3 action asks for Face ID.

Hand back: append a `## Close-out, <date>` section to this file (what changed and why, what is now fixed, what is left). Commit only your own files, by name.
