# 132. Ask for Face ID only when the app opens and in About me

2026-12-10. Owner direction: "i only want the app to ask for faceid when opening and then when i try to go into about me. its asking for face id too often".

**Model: Default (Opus 5.5); Default review (it touches the approval signature). Lane BX. Waits on nothing.**

## Orientation

You pick up a security flow change in the Kessik iOS app. Read, in order: `Kessik/SSH/LoginGate.swift`, `Kessik/SSH/EnclaveKey.swift`, `ApprovalKey` in `Kessik/Features/Assistant/BridgeLink.swift` (lines 50 to 200), `Kessik/Features/Settings/SecuritySection.swift`, `Kessik/App/KessikApp.swift`, `Kessik/App/RootView.swift` (its scenePhase handling), `Kessik/Features/Assistant/FactsView.swift` (About me), and the tests that cover them (grep KessikTests for LoginGate, EnclaveKey, ApprovalKey, SecuritySection).

Session rules: files have no em dashes, no contractions, no emojis, straight quotes. The repo is public: no personal names, no private data. Commit only your own files, by name. No Co-Authored-By trailer, no "Generated with" line. Do not push. Do not edit PASSOFF.md or HANDOFF.md. Never retry a denied call. Use Context7 for LocalAuthentication and Security framework questions.

## Why this exists

Today Face ID runs at each SSH login (when Require Face ID is on), at each Secure Enclave key signature, and at each approval signature. With task threads and job approvals the owner sees it many times an hour. The owner wants one check when the app opens and one each time About me opens, and nothing else.

## What is fixed

- The app locks on a cold launch, and when it returns from the background after more than 5 minutes there. A shorter trip (to copy a code, to answer a message) does not lock it. While locked, a plain cover hides all content, and the app switcher snapshot shows the cover too (cover on `.inactive` and `.background`).
- One unlock gives one `LAContext`, held in memory only, and dropped at each lock. The SSH login gate, the Secure Enclave login key and the approval key all use that context and show no prompt of their own while it is valid. If a key refuses the context (a passcode unlock cannot open a `.biometryCurrentSet` key), that one operation falls back to its own Face ID prompt as today. Find out from the docs whether a context that passed `evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics)` opens a key made with `[.privateKeyUsage, .biometryCurrentSet]`, and write the answer, with its source, in the close-out. If it does not, call `evaluateAccessControl` for each key on the same context at unlock time only if that adds no extra prompt; otherwise say so and keep the per-signature prompt for that key.
- The unlock uses Face ID with the device passcode as the fallback (`.deviceOwnerAuthentication`).
- About me asks for Face ID each time it opens, with a fresh context, not the app context. A failed or canceled check shows a locked state with a retry button and no facts.
- The key access controls do not change. The keys stay `.biometryCurrentSet`. The server side does not change: it checks the signature, not how Face ID ran.
- Settings > Security: the Require Face ID switch becomes "Lock Kessik with Face ID", on by default, also for an install where the old value was off (migrate once). Turning it off asks for Face ID first, as today. With the lock off, the old behaviour stays: each signature and key asks for itself.
- An approval with no valid app context (lock off, or a passcode unlock) still asks Face ID for that signature. Voice and chips never approve; nothing here changes that.

## Do these, in order

1. Add `Kessik/Security/AppLock.swift`: an observable lock state with the clock and the authenticator injected, `unlock()`, `lock()`, the 5-minute rule, and the shared context.
2. Wire it in KessikApp or RootView: the cover, the scenePhase handling, the unlock on appear. Do not edit `Kessik/App/Shell.swift` (row 131 owns it).
3. Pass the app context to LoginGate, EnclaveKey.unlock and ApprovalKey.unlock, with the fallback above.
4. Gate About me in FactsView.
5. The Settings switch and its migration.
6. Tests with a fake authenticator and a fake clock: cold launch locks; 4 minutes away does not lock, 6 minutes does; a login and an approval after unlock call the authenticator zero more times; About me calls it once on each open; the lock drops the context; with the lock off, each operation asks as today; the migration turns the lock on once.

## Not in scope

The server, the bridge, the key formats, the approval levels, the Kessik Home target, rows 126, 130 and 131 files (Shell.swift, ChatView, TasksView, ChatDrawer, CapabilitiesView).

## Files it owns

Kessik/Security/AppLock.swift (new), Kessik/App/KessikApp.swift, Kessik/App/RootView.swift, Kessik/SSH/LoginGate.swift, Kessik/SSH/EnclaveKey.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/FactsView.swift, Kessik/Features/Settings/SecuritySection.swift, KessikTests/AppLockTests.swift (new), and the existing tests of those files.

## Hand back

Gates: `xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` exits 0; `scripts/check-public.sh` clean. Append `## Close-out, <date>` with the context answer and its source, what the owner sees, and what is owed.

## Close-out, 2026-12-11

Built on branch `row-132-build`. Not merged, not pushed.

### Gates

- `xcodegen generate`: project created.
- `xcodebuild test -scheme Kessik ...`: exit 65. 503 tests, 1 failure, and it is `ImageUploadTests.testOtherImagesBecomeJPEG`, the known one. All 19 AppLockTests pass.
- `xcodebuild test -scheme 'Kessik Home' ...`: exit 0, `** TEST SUCCEEDED **`.
- `scripts/check-public.sh`: clean. Only the generic half ran: the worktree has no `Config/personal-words.txt`.

### The context answer, with its source

Context7 was not in this session. The source is Apple's own documentation, read through its JSON endpoint on 2026-12-11.

- `kSecUseAuthenticationContext` (Security): "If this key is specified with a context that has been previously authenticated, the operation will succeed without asking user for authentication." CryptoKit's `SecureEnclave.P256.Signing.PrivateKey(dataRepresentation:authenticationContext:)` passes the context the same way.
- `evaluateAccessControl(_:operation:localizedReason:reply:)` (LocalAuthentication): "You should not assume that a previous successful evaluation of an access control necessarily leads to a subsequent successful evaluation."
- The docs do not say whether a context that passed `.deviceOwnerAuthentication` with the passcode satisfies a `.biometryCurrentSet` key. They say nothing to show that it does, and the flag means biometry only.

Answer: a context that passed Face ID is "previously authenticated", so the documentation says that the key opens with no prompt. A passcode unlock is not documented to open a `.biometryCurrentSet` key. The build does not depend on either case. The app context has `interactionNotAllowed = true` after the unlock, so it can never show a prompt. Each key checks the app context first (`evaluateAccessControl`, plus a test signature for the login key). If that check fails, that one operation shows its own Face ID prompt on a fresh context, as before. No extra prompt is added at unlock time. The access controls of the keys do not change.

### What changed

- `Kessik/Security/AppLock.swift` (new). `AppLock`: the observable lock state, with the switch, the unlocker and the clock injected. It has `unlock()`, `lock()`, the rule of more than 5 minutes in the background, the scene handling, and the shared context in a thread-safe store. `contextWhenUnlocked()` makes a login that starts behind the cover wait for the unlock and not prompt. The file also has `KeySignAccess`, which tries the app context first and then the key's own prompt; `PageGate`, the check that runs each time About me opens; and the cover view in its own window above all sheets.
- `KessikApp.swift`: runs the migration (once, the lock is on), shows no content until the first unlock of a launch, follows `scenePhase`, and shows the cover window on `.inactive` and `.background`. `RootView.swift` and `Shell.swift` do not change.
- `LoginGate.swift`: `isRequired` is true only when the lock is on and the app is not unlocked. It gets `appContext` and gives that context to the Secure Enclave key.
- `EnclaveKey.swift`: `unlock(for:appContext:)` uses the app context when it opens the key. Otherwise it shows its own prompt, once.
- `BridgeLink.swift`: `ApprovalKey.unlock` takes the app context. `signed` falls back to a prompt of its own if the key does not sign with the app context.
- `FactsView.swift`: About me checks Face ID with a fresh context each time it opens. A failed or canceled check shows "About me is locked. Face ID opens it." and Try again, and reads no facts.
- `SecuritySection.swift`: the switch is "Lock Kessik with Face ID" and is on by default. Turning it on is the unlock. Turning it off asks Face ID first, then drops the context. A note under the switch tells what each state does, for each edition.
- Tests: `KessikTests/AppLockTests.swift` (new, 19 tests). The `EnclaveKeyTests` closure now takes the context argument.

### What the owner sees

- On a cold launch, a plain cover and one Face ID prompt (the passcode is the fallback). Nothing loads or logs in before it passes. A cancel leaves the cover with an Unlock button.
- When the owner leaves for 5 minutes or less, there is no prompt on return. After more than 5 minutes, the cover and one prompt. The app switcher always shows the cover.
- Logins, the Secure Enclave key and approvals show no prompt after a Face ID unlock. After a passcode unlock, the Secure Enclave key and each approval ask for Face ID themselves, as before.
- About me asks for Face ID each time it opens.
- Settings > Security shows "Lock Kessik with Face ID", on. With it off, each Secure Enclave login and each approval asks for itself.
- A phone with no passcode opens without a lock, because no check can pass there.

### What is owed

- A check on the phone that matters most: after a Face ID unlock, a Secure Enclave login and a job approval show no prompt. The simulator cannot prove this. If the phone still prompts, the fallback is working and Apple's context reuse is narrower than documented. The fix then is to drop `interactionNotAllowed` or to evaluate each key at unlock time. Both cost a prompt.
- `INFOPLIST_KEY_NSFaceIDUsageDescription` in `Config/Base.xcconfig` (not a file of this row) speaks only of the SSH key. It could say that Face ID unlocks Kessik.
- The public Kessik also locks by default, so a new user sees the Face ID permission sheet at first launch, before onboarding. The owner decides if the public edition should keep that default.
- About me does not ask again if the app locks and unlocks while it stays open. The app unlock covers that case.
- A Default review is due on the approval signature path (`BridgeLink.signed`, `ApprovalKey.unlock`, `KeySignAccess`).

## Fix round 1, 2026-12-11

Main (items 122 and 131) merged into `row-132-build` first, with no conflicts. Code commit `da91cdb`.

### Findings fixed

- B1. The away time now uses `CLOCK_MONOTONIC_RAW` (`clock_gettime_nsec_np`), which counts sleep and does not move with the time of day. It is injected as `now: () -> TimeInterval?`. `AppLock.shouldLock` locks when the time away is more than 5 minutes, when the clock went back, or when the clock could not be read at either end.
- N5. `LoginGate` now reads one `appState` (`AppLock.loginState()`): the context and the decision come from one step on the main actor, after any wait. `isRequired` alone is used only by gates with no app lock (tests, `SessionsSheet`).
- N6. The root view draws the cover too, and each change of the scene calls `LockWindow.show` again. A cover with no scene window still has its Unlock button.
- N7. About me: `PageGate.showsContent` is the one decision. The view uses it, and `load()` returns early unless it is true. The fallback after a signature is now one shared function, `KeySignAccess.run`, and `BridgeLink.signed` (through `ApprovalKey.withKey`) and `EnclaveKey.unlock` both use it. The tests now use the `isRequired` rule of `LoginGate.live` (`AppLock.loginRequired`).
- Owed item 3 (coordinator decision for the owner). The lock stays on by default. On a new install it waits for the first-run flow: no cover and no prompt, and logins act as with the lock off. `setupFinished` starts the lock when `onboardingDone` turns true. An install with the flow done locks at once.
- Owed item 2. `NSFaceIDUsageDescription` now names the app unlock, About me, the login key and the approval key.
- N4. About me closes on each app lock (`PageGate.appLockChanged`), and the unlock that follows asks for About me again.

### Gates

- `xcodegen generate`: project created.
- Kessik: exit 65. 518 tests, 1 failure, the known `ImageUploadTests.testOtherImagesBecomeJPEG`. AppLockTests has 34 tests and all pass.
- Kessik Home: exit 0, `** TEST SUCCEEDED **`.
- `scripts/check-public.sh`: clean (the generic half only; the worktree has no personal-words file).

### Mutants run (all at once, AppLockTests only, then reverted)

1. `> awayLimit` to `>=`: killed by `testExactlyFiveMinutesDoesNotLock` and `testShouldLockRule`.
2. The `now >= leftAt` guard removed: killed by `testClockGoingBackLocks`.
3. `showsContent` as `state != .locked` (the list shows while checking): killed by `testAboutMeShowsNothingBeforeTheCheckPasses` and `testAboutMeAsksAgainAfterAnAppLock`.
4. No retry after a failed signature with the app context: killed by `testSignatureThatFailsWithTheAppContextAsksOnce`.
5. `isRequired` read again after `appState`: killed by `testGateReadsTheAppStateOnce`.

### Still owed

- The phone check from the first close-out: after a Face ID unlock, a Secure Enclave login and a job approval show no prompt.
- The comment line above `NSFaceIDUsageDescription` in `Config/Base.xcconfig` still names the old "Require Face ID setting". Only the value line was in scope.

Sign-off, 2026-12-11. Builder Opus 5.5; Default audit blocking (B1, wall clock); fix round 1; Default re-audit non-blocking (N-a and N-b pinned at landing, N-c open: KeySignAccess.run retries on any error from body, still one prompt). Owed: the owner's phone check that a Secure Enclave login and a job approval ask nothing after a Face ID unlock.
