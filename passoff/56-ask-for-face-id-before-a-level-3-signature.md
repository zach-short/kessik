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

## Close-out, 2026-12-10

### What changed and why

- `Kessik/Features/Assistant/AssistantModels.swift`, enum `Approval`: `biometricLevel` (4) is gone. Its one caller was the key choice. In its place, `faceIDLevel = 3` is the level from which the phone signs only with the biometric key. The new name keeps it apart from the bridge's `BIOMETRIC_LEVEL` (4), which means something else: the level from which the bridge refuses the tap key. `signedLevel` (3) keeps its own name and meaning: the floor that every signature carries, as `SIGNED_LEVEL` on the bridge.
- The key choice is now two small steps, so each can be read and tested alone: `signedLevel(for:level:)` gives `max(floor, level, signedLevel)` and throws for an unknown kind or a level outside 1 to 4; `use(atLevel:)` gives `biometric` at `faceIDLevel` and above, `tap` below. `use(for:level:)` is the two in a row.
- `Kessik/Features/Assistant/BridgeLink.swift`: comments and one error text only. The breaker-off doc and the `signed` doc now say that Face ID runs. The `ApprovalKey` doc says that no signature picks the tap key today. The text when Face ID is not set up now says "Level 3 and 4 approvals need it." No signing code changed: `signed` already called `ApprovalKey.unlock(use)`, which asks for Face ID for the biometric key and returns nil for the tap key.
- `KessikTests/BridgeTests.swift`: `testLevelPicksTheKey` now expects `biometric` at level 3 (breaker-off, permission-allow, release) and for a kind whose floor is 4 at any level. New `testFaceIDStartsAtLevel3AndTapStaysBelowIt`: levels 1 and 2 give `tap`, levels 3 and 4 give `biometric`, both keys still exist. New `testEverySignatureAsksForFaceID`: for every kind in `floors` and every level 1 to 4, the signed level is `max(floor, level, 3)` and the key is `biometric`. `testSignBuildsThePayloadTheBridgeReads` now expects the signer to get `biometric` for breaker-off at level 3.

### What is now fixed

- A level 3 signature (today only the breaker-off in `BridgeLink.breakerOff`, the one caller of `signed`) uses the biometric key, so Face ID runs before the Secure Enclave signs. A phone left unlocked cannot approve it with no prompt.
- The bridge needs no change. `bridge/signature.py` `require` accepts `tap` or `biometric` at level 3 and only `biometric` at level 4. A biometric signature at level 3 passes as before. The phone is now stricter than the bridge at level 3, which is allowed.
- Levels 1 and 2: the brief asked that they do not pick the biometric key. At the level-to-key step (`use(atLevel:)`) they do not: they give `tap`, and the test proves it. But no signature is made at level 1 or 2. The phone and the bridge both lift every signature to level 3 (`signedLevel`, `SIGNED_LEVEL`), so a request for a kind whose floor is 1 or 2 is signed as level 3 and asks for Face ID. That lift is not new; it was there before this row. I kept it, because to drop it would let the phone sign with the tap key a signature that the bridge reads as level 3. That would weaken the rule this row adds.

### What is left

- The tap key is still made, kept in the Keychain and pinned on the Mac, but no code path signs with it now. It is not removed, as the brief says. Zach can decide later if it should go; removing it is a phone row and a home-server row (the pin file and `USES`).
- Bridge, optional: the bridge still accepts the tap key at level 3. If Zach wants the Mac to enforce decision 10 too, set `BIOMETRIC_LEVEL` to 3 in `bridge/kinds.py`. That is a home-server row, not this one.
- Zach checks on the phone: turn the breaker off from the app; Face ID must show before the signature.

## Deep review, 2026-12-10

Fable 5.2 Deep review: non-blocking. Gates on the merge with main: Kessik 473, only the known image test fails; Kessik Home 155, 0 failures; check-public clean (generic half). Mutant `use(atLevel:)` at `>= 4` fails four tests. The biometric key is `[.privateKeyUsage, .biometryCurrentSet]`, so the passcode cannot stand in; with Face ID locked out, no approval is possible from the phone.

Correction to the close-out: `breakerOff` has no caller in the app yet, so the phone check cannot be done today. It moves to item 65, which adds the first signing control (N1).

Open: N2 (the tap key still signs with no prompt, and the bridge accepts it at level 3; `ApprovalKey.sign` takes `.tap` from any caller), N3 (stale "signed tap" text in `ChatCardView.swift:264`, `docs/design/calm-workflow-2026-12-10.md:179` and home-server `bridge/kinds.py:6`), N4 (a test local named `tap` in `BridgeTests.swift:186`). These wait on the owner answer about the Mac check and the tap key.
