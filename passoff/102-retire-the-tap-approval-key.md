# 102. Retire the tap approval key

*Opened 2026-12-10, from the Deep (Fable 5.2) review of item 56. The owner approved this row on 2026-12-10.*

**Model: Default (Opus 5.5); Deep review. Lane AV. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 199.**

## Who you are and what to read first

You are the builder of item 102 on the Kessik board (`PASSOFF.md`). Read `passoff/56-ask-for-face-id-before-a-level-3-signature.md` in full (its close-out and Deep review), then home-server item 199 (`/Users/zachshort/Developer/home-server/passoff/199-require-the-face-id-key-at-level-3-on-the-mac.md`, read only), then the files below.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. No sudo; never type a password.

## Why this exists

Owner decision 10: a level 3 signature needs Face ID. Item 56 made every signature use the Face ID key, and item 199 makes the Mac refuse the tap key at level 3. The tap key is still made and pinned on the phone. It signs with no prompt and has no use. A key that signs with no prompt is a risk with no benefit, so it goes.

## What is fixed

- The phone makes, lists and pins only the biometric key. `Approval.Use` keeps no `.tap` case, or keeps it only to read an old pin line, never to sign.
- `ApprovalKey.sign` cannot sign with a key that has no biometric access control (review N2). A test proves a call with the old tap use throws.
- Do not make new biometric keys: a new key needs a new root pin on the Mac. The existing biometric key and its pin line stay as they are.
- The pin sheet text ("these two lines", `Kessik/Features/Assistant/FactsView.swift` near line 400 on 2026-12-10) speaks of one line.
- The old tap key item in the keychain is deleted by the app on the next launch, once, and the deletion is safe to run twice.
- Stale text (review N3): `Kessik/Features/Assistant/ChatCardView.swift` near line 264 ("a signed approval stays a signed tap") and `docs/design/calm-workflow-2026-12-10.md` near line 179 ("with one signed tap") say Face ID and a signature.
- Review N4: the local named `tap` in `KessikTests/BridgeTests.swift` near line 186 is renamed `key`. The test vector that starts with `tap` (`testVectorCheckedByTheBridgeVerifier`) changes to a biometric vector that the bridge verifier still accepts.

## Do these, in order

1. Confirm home-server item 199 is DONE. If not, stop.
2. Remove the tap key from the pin lines, the key generation and the signing path, with the throw in `ApprovalKey.sign`.
3. The one-time keychain clean-up on launch.
4. The texts and the tests above.
5. In the close-out, write the home-server step that comes next: remove `tap` from `USES` in `bridge/signature.py` once no phone pins it. Tell the owner that the tap line in the root-owned pin file can then be removed, with the command for them to run.

## Not in scope

- Any bridge or home-server file. New keys. The login gate (`LoginGate.swift`).

## Files it owns

Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/FactsView.swift, Kessik/Features/Assistant/ChatCardView.swift, KessikTests/BridgeTests.swift, docs/design/calm-workflow-2026-12-10.md

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. The owner checks on the phone, once item 65 adds a signing control: Face ID shows, and the bridge log shows `use: biometric`. Append a `## Close-out, <date>` section to this file.

## Close-out, 2026-12-10

Built on branch `row-102-build` by the Default (Opus 5.5) builder. A Deep review follows. Step 1: home-server item 199 is committed on home-server main (48195d3), so the Mac already refuses the tap key at every level.

### What changed and why

- `Kessik/Features/Assistant/AssistantModels.swift`: `Approval.Use` keeps `tap` only so that an old pin line can be read and the old Keychain item can be named. It is no longer `CaseIterable`; the new `Use.made` is `[.biometric]`, the keys the phone makes, lists and pins. `faceIDLevel` and `use(atLevel:)` are gone: with no tap key there is no level-to-key choice. `use(for:level:)` still checks the kind and the level, then gives `biometric`.
- `Kessik/Features/Assistant/BridgeLink.swift`, `ApprovalKey`: `exists`, `lines()` and `generate()` work on `Use.made` only, so the phone makes, lists and pins one line. New `requireBiometric(_:)` throws for any use that is not `biometric`. `sign` calls it first, before a key is read (review N2). `unlock` calls it too and now returns a context, never nil. `accessControl` calls it and always gives `[.privateKeyUsage, .biometryCurrentSet]`, so no code path can make a key without biometric access control. New `retireTapKey(keychain:defaults:)` deletes the `approval-tap` Keychain item once and sets the UserDefaults mark `approvalTapKeyRetired`. Error texts speak of one key.
- `Kessik/App/KessikApp.swift` (not in the owned list; one call, inside `#if KESSIK_HOME`): `init` calls `ApprovalKey.retireTapKey()`. The app has no other launch hook, and the call must run on launch. Row 110 does not own this file.
- `Kessik/Features/Assistant/FactsView.swift`: the pin sheet says "Add this line", "this key after Face ID", "Copy line", "Make key", "Make a new key", and the dialog says the old key and its line.
- `Kessik/Features/Assistant/ChatCardView.swift` (N3): "a signed approval stays Face ID and a signature".
- `docs/design/calm-workflow-2026-12-10.md` (N3): the breaker line (179) says Face ID and a signature. The levels line (269) said "3 one signed tap in Kessik"; it now says levels 3 and 4 are Face ID and a signature with the biometric key. Other "signed tap" phrases in that file name the person's approval in general and were left.
- `KessikTests/BridgeTests.swift`: `testFaceIDStartsAtLevel3AndTapStaysBelowIt` is replaced by `testOnlyTheBiometricKeyIsMade`. New `testSignRefusesTheTapKey`: `sign(.tap, ...)` and `unlock(.tap, ...)` throw the retired-key error; `sign(.biometric, ...)` gets past the check and fails only for the missing simulator key. New `testRetireTapKeyDeletesOnlyTheTapItemOnce`, on a test Keychain service and a test defaults suite: the tap item goes, the biometric item stays, a second launch skips it, and a run with nothing to delete is safe. N4: the local `tap` is `key`. The vector in `testVectorCheckedByTheBridgeVerifier` now starts with `biometric`, with the same point and signature (the use is not in the signed bytes). Home-server `bridge/signature.py` `parse_keys`, `parse_payload` and `verify` with uses `("biometric",)` accept it (run read only, from the session scratchpad, with `python3 -B`). The fixture writer makes only biometric lines.

### Gates, 2026-12-10, from the worktree after `git merge --ff-only main`

- `xcodegen generate`: done.
- `Kessik`: exit 65. 483 tests, 1 failure, the known `ImageUploadTests.testOtherImagesBecomeJPEG`. Kessik Home tests in the same run: 172, 1 skipped (the fixture writer), 0 failures.
- `Kessik Home`: exit 0. 172 tests, 1 skipped, 0 failures.
- `scripts/check-public.sh`: clean (generic half; no personal words file in the worktree).

### What is fixed

- The phone makes, lists and pins only the biometric key. No call can sign, unlock or make a key with the tap use: each throws.
- The old tap key handle is deleted from the Keychain on the first launch of this build, once. The existing biometric key and its pin line are not touched; no new key is made.

### What is left

- Home-server, next step (a new home-server row): remove `tap` from `USES` in `bridge/signature.py` and from the line check and its message (lines 183 to 184 on 2026-12-10), so a pin with a tap line is refused as a bad line. Change the tap cases in `eval/bridge_selftest.py` to match (the `KEYS_TEXT` pin, the `199:` cases, the level 4 tap refusals, the `scripts/19-key-pin.sh` cases and the OpenSSL vector key line). Do it once no phone pins a tap key, that is, after this build is on the phone.
- The owner: after that, remove the tap line from `approval-keys.txt` in the library and push. Then, from the home-server checkout, with `LIBRARY` set to the library checkout, run:
  `git -C "$LIBRARY" show origin/main:approval-keys.txt | grep '^biometric ' | sudo /bin/bash scripts/19-key-pin.sh install`
  Check the fingerprint against the phone and type `pin`. Then `bash scripts/19-key-pin.sh check` and `bridge status` (`key_pin`) must list one key. Until then the tap line in the root-owned pin is inert, because the Mac refuses the tap key at every level (item 199).
- The owner checks on the phone once item 65 adds a signing control: Face ID shows, and the bridge log shows `use: biometric`.

## Sign-off, 2026-12-10

Builder Opus 5.5, branch `row-102-build` (071f7ae). Deep review by Fable 5.2 on `row-102-audit`: non-blocking, gates reproduced (Kessik exit 65 with only the known image test, Kessik Home exit 0 with 172 tests, check-public clean), mutation checks done. No relay pass, no fix round. Landed on main by merge; main had moved with board files only, so the gates were not run again. The extra file `Kessik/App/KessikApp.swift` (4 lines) was accepted by the board session.

Correction to "What is left" (review N1): the order above is wrong. With `tap` gone from `USES`, the bridge rejects a pin that still holds a tap line, so it would refuse every signature until the re-pin. The right order:

1. This build is on the phone.
2. The owner removes the tap line from `approval-keys.txt` in the library, pushes, and re-pins with the command above. That command works today.
3. Then the home-server row removes `tap` from `USES` in `bridge/signature.py` and from the `tap|biometric` case in `scripts/19-key-pin.sh`, and changes the self-test cases.

Findings, open:
- N2: `retireTapKey` sets its mark even when the delete fails, because `Keychain.delete` ignores the status. A stricter version sets the mark only on success or item-not-found. Low risk: the item left is inert.
- N3: item 199 needs the owner's `make bridge-install` before the installed bridge refuses the tap key; the close-out assumed it was installed.
- N4: `docs/design/calm-workflow-2026-12-10.md` lines 271, 308 and 319 still say "signed tap".
- N5: `ApprovalKey.keychain` and `account` are internal now, for the tests.

## Owner steps done, 2026-12-10

The owner ran `make bridge-install` (bridge 4b4d810), the board session removed the tap line from the library (7a70b84), and the owner re-pinned from the mini. `scripts/19-key-pin.sh check` lists one key: `biometric`, owner 0. The home-server step (remove `tap` from `USES` and from `19-key-pin.sh`) can now run: home-server item 212.
