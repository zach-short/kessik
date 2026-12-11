# 119. Show the quiet-window notice in the foreground and sign its display receipt with a no-biometry receipt key

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Deep (Fable 5.2); Deep review. Lane BM. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 211, 102.**

## Who you are and what to read first

You are the builder of item 119 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-H of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Deep (Fable 5.2); Deep review. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, section 12.1 (the quiet window, steps 1 to 5), Q-E in section 12.3, and the "Quiet window" row of section 15.
3. `docs/design/answer-jobs-from-chat-review-3-2026-12-10.md`, finding M6.
4. Item 102 and its close-out (the tap key is retired; this key differs). Home-server item 211 and its close-out (the receipt verb and the `receipt` use word), read only.
5. `Kessik/Features/Assistant/BridgeLink.swift` (`ApprovalKey`, near line 86 on 2026-12-10) and `Kessik/Features/Assistant/AssistantModels.swift` (`enum Approval`, near line 432).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes.
- Public repository: no personal names and no private data. Say "the owner".
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- No sudo. Never type a password. A step that needs root is a command the owner runs; print it, do not run it.
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- Money never becomes autonomous. Passwords and sudo go only through the narrow paths (owner answer Q-A): named root commands through the root broker, a password manager hand-off the owner approves per item on the phone, scoped tokens per service. No general password or sudo power.
- Stakes: the paid projects are listed in the "Stakes" section of `~/Developer/zach-short/library/projects.md`; every other project is a passion project, and a project not on the list counts as paid. Do not copy project names from that list into a public file.
- Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

Store submission may become autonomous for a passion project, but only after the owner has truly seen a notice and had 30 minutes to cancel. A notice that only reached a locked phone proves nothing. So the window starts only on a receipt that the phone signs while Kessik is in the foreground with the notice on screen. The decision Q-E binds: no autonomous store submission until this receipt exists.

## What is fixed

Read these before changing anything; do not reopen them.

- A second Secure Enclave key, use word `receipt`: access needs an unlocked device (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), no biometry. It is made on its own. Do not regenerate the biometric key: `ApprovalKey.generate()` today remakes every use in `Approval.Use.allCases`, which would replace the pinned biometric key and need a new root pin. Make and pin the receipt key apart.
- The receipt is a signature over (notice id, project, version, build, commit, time) for the kind `window-receipt` only.
- Review 3, M6: the function that uses the receipt key takes no kind argument. It builds the `window-receipt` message itself. No other code path can reach the receipt key.
- Kessik signs a receipt only while its scene is active in the foreground and the notice card is on screen. Never from a notification handler, never from a background wake.
- The notice card says "Submitting version X (build B, commit C) of <project> in 30 minutes. Cancel?" with one Cancel button (no signature; it only stops). It also says that a submission can be withdrawn from review only where the store allows it.
- The pin line for the new key is added by the owner through `scripts/19-key-pin.sh` once home-server item 211 accepts the `receipt` use word. Print the command; never run it. A `receipt` line in the pin before the bridge knows the word makes the pin refuse every signature (`bridge/signature.py:185`), so the order is: item 211 deployed, then the pin line.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm home-server item 211 and item 102 are DONE. If not, stop.
3. Add the `receipt` use and its key, made and stored apart from the biometric key.
4. Add the receipt signer with no kind argument.
5. Build `QuietWindowCard.swift` with Cancel and the foreground-only receipt.
6. Tests in `QuietWindowTests.swift`: no receipt is signed from a background state or a notification handler path; the signer cannot sign any kind but `window-receipt`; making the receipt key leaves the biometric key unchanged.
7. In the close-out, print the owner's pin step and its order.

## Ask before building

None for the owner. Q-E is decided: no autonomous store submission until this receipt exists.

## Not in scope, whoever asks

- The bridge side of the window (home-server item 211).
- The tap key (item 102).
- Any home-server file, and running the pin script.

## Files it owns

Kessik/Features/Assistant/QuietWindowCard.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/QuietWindowTests.swift, project.yml

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

An independent Deep (Fable 5.2) reviewer reads the diff in its own worktree, read only, before the item closes, and tries to make the receipt key sign another kind or sign in the background. Fix its findings or record in the close-out why one stands.

What the owner should see: A notice in the open app shows the version and a Cancel button; nothing starts while the phone is locked or the app is in the background.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.
