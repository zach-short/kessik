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
