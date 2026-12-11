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
