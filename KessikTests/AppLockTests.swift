import XCTest
import CryptoKit
import LocalAuthentication
import Security
@testable import Kessik

/// Item 132: Face ID when the app opens, after more than five minutes away, and each time About me
/// opens. Nothing else asks while the app context is valid.
@MainActor
final class AppLockTests: XCTestCase {
    /// Counts the app unlocks and answers with `result`.
    private final class FakeUnlocker: AppUnlocker {
        var result: LoginGate.Failure?
        var calls = 0
        var given: [LAContext] = []

        init(result: LoginGate.Failure? = nil) {
            self.result = result
        }

        func unlock(reason: String) async throws -> LAContext {
            calls += 1
            if let result { throw result }
            let context = LAContext()
            given.append(context)
            return context
        }
    }

    /// Counts every Face ID check that is not the app unlock.
    private final class FakeAuthenticator: Authenticator {
        var result: LoginGate.Failure?
        var calls = 0

        init(result: LoginGate.Failure? = nil) {
            self.result = result
        }

        func authenticate(reason: String) async throws {
            calls += 1
            if let result { throw result }
        }
    }

    /// A monotonic clock the test moves by hand. Nil reads as a clock that cannot be read.
    private final class Clock {
        var now: TimeInterval? = 1_000_000

        func advance(_ seconds: TimeInterval) {
            now = now.map { $0 + seconds }
        }
    }

    private func makeLock(on: Bool = true, _ unlocker: FakeUnlocker, _ clock: Clock = Clock(),
                          setupDone: Bool = true) -> AppLock {
        AppLock(isOn: { on }, unlocker: unlocker, now: { clock.now }, setupDone: setupDone)
    }

    /// Unlocks, goes to the background, moves the clock with `away`, and comes back.
    private func roundTrip(_ lock: AppLock, _ clock: Clock, away: (Clock) -> Void) async {
        await lock.unlock()
        lock.scenePhaseChanged(.inactive)
        lock.scenePhaseChanged(.background)
        away(clock)
        lock.scenePhaseChanged(.inactive)
        lock.scenePhaseChanged(.active)
    }

    /// Waits for the unlock task that an active scene starts, and lets other tasks run.
    private func settle(_ lock: AppLock? = nil) async {
        await lock?.pendingUnlock?.value
        for _ in 0..<20 { await Task.yield() }
    }

    /// A login gate wired as `LoginGate.live` is, with its `isRequired` rule, on this lock.
    private func gate(_ lock: AppLock, on: Bool = true, _ authenticator: FakeAuthenticator,
                      enclaveContexts: @escaping (LAContext?) -> Void = { _ in }) -> LoginGate {
        let store = lock.store
        return LoginGate(
            isRequired: { AppLock.loginRequired(on: on, store: store) },
            authenticator: authenticator,
            readKey: { nil },
            readSavedPassword: { _ in "saved" },
            usesEnclaveKey: { false },
            unlockEnclaveKey: { _, context in enclaveContexts(context); return nil },
            appState: { await lock.loginState() }
        )
    }

    private func access() throws -> SecAccessControl {
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], &error
        ) else { throw error!.takeRetainedValue() as Error }
        return access
    }

    // MARK: The lock

    func testColdLaunchLocksAndAsksOnce() async {
        let unlocker = FakeUnlocker()
        let lock = makeLock(unlocker)
        XCTAssertTrue(lock.isLocked)
        XCTAssertFalse(lock.hasUnlocked)
        XCTAssertTrue(lock.covered)
        lock.scenePhaseChanged(.active)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 1)
        XCTAssertFalse(lock.isLocked)
        XCTAssertTrue(lock.hasUnlocked)
        XCTAssertFalse(lock.covered)
        XCTAssertTrue(lock.context === unlocker.given.first)
    }

    func testFourMinutesAwayDoesNotLock() async {
        let unlocker = FakeUnlocker()
        let clock = Clock()
        let lock = makeLock(unlocker, clock)
        await lock.unlock()
        lock.scenePhaseChanged(.inactive)
        lock.scenePhaseChanged(.background)
        XCTAssertTrue(lock.covered, "the app switcher shows the cover")
        clock.advance(4 * 60)
        lock.scenePhaseChanged(.inactive)
        lock.scenePhaseChanged(.active)
        await settle(lock)
        XCTAssertFalse(lock.isLocked)
        XCTAssertFalse(lock.covered)
        XCTAssertEqual(unlocker.calls, 1)
        XCTAssertNotNil(lock.context)
    }

    func testSixMinutesAwayLocksAndAsksAgain() async {
        let unlocker = FakeUnlocker()
        let clock = Clock()
        let lock = makeLock(unlocker, clock)
        await lock.unlock()
        let first = lock.context
        lock.scenePhaseChanged(.background)
        clock.advance(6 * 60)
        lock.scenePhaseChanged(.active)
        XCTAssertTrue(lock.isLocked)
        XCTAssertNil(lock.context, "the lock drops the old context at once")
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 2)
        XCTAssertFalse(lock.isLocked)
        XCTAssertFalse(lock.context === first)
    }

    func testExactlyFiveMinutesDoesNotLock() async {
        let clock = Clock()
        let lock = makeLock(FakeUnlocker(), clock)
        await roundTrip(lock, clock) { $0.advance(5 * 60) }
        XCTAssertFalse(lock.isLocked)
        XCTAssertNotNil(lock.context)
    }

    func testFiveMinutesAndOneSecondLocks() async {
        let clock = Clock()
        let lock = makeLock(FakeUnlocker(), clock)
        await roundTrip(lock, clock) { $0.advance(5 * 60 + 1) }
        XCTAssertTrue(lock.isLocked)
        XCTAssertNil(lock.context)
    }

    /// Review B1: a clock that goes back must not keep the context alive.
    func testClockGoingBackLocks() async {
        let clock = Clock()
        let lock = makeLock(FakeUnlocker(), clock)
        await roundTrip(lock, clock) { $0.advance(-60 * 60) }
        XCTAssertTrue(lock.isLocked)
        XCTAssertNil(lock.context)
    }

    func testUnreadableClockLocks() async {
        let clock = Clock()
        let lock = makeLock(FakeUnlocker(), clock)
        await roundTrip(lock, clock) { $0.now = nil }
        XCTAssertTrue(lock.isLocked)
        let unreadableAtStart = Clock()
        unreadableAtStart.now = nil
        let other = makeLock(FakeUnlocker(), unreadableAtStart)
        await roundTrip(other, unreadableAtStart) { $0.now = 1_000 }
        XCTAssertTrue(other.isLocked)
    }

    func testShouldLockRule() {
        XCTAssertFalse(AppLock.shouldLock(leftAt: 100, now: 100))
        XCTAssertFalse(AppLock.shouldLock(leftAt: 100, now: 400))
        XCTAssertTrue(AppLock.shouldLock(leftAt: 100, now: 401))
        XCTAssertTrue(AppLock.shouldLock(leftAt: 100, now: 99))
        XCTAssertTrue(AppLock.shouldLock(leftAt: nil, now: 100))
        XCTAssertTrue(AppLock.shouldLock(leftAt: 100, now: nil))
    }

    func testMonotonicClockReadsAndMovesForward() throws {
        let first = try XCTUnwrap(AppLock.monotonicNow())
        let second = try XCTUnwrap(AppLock.monotonicNow())
        XCTAssertGreaterThanOrEqual(second, first)
    }

    /// Review N-a: the away clock is the one that counts sleep. `mach_continuous_time` counts sleep;
    /// `CLOCK_UPTIME_RAW` does not, so a switch to it is off by the time this Mac or phone has slept.
    func testMonotonicClockCountsSleep() throws {
        var timebase = mach_timebase_info_data_t()
        XCTAssertEqual(mach_timebase_info(&timebase), KERN_SUCCESS)
        let continuous = TimeInterval(mach_continuous_time()) * TimeInterval(timebase.numer)
            / TimeInterval(timebase.denom) / 1_000_000_000
        let clock = try XCTUnwrap(AppLock.monotonicNow())
        XCTAssertEqual(clock, continuous, accuracy: 0.5)
    }

    // MARK: The first-run flow

    func testNewInstallWaitsForTheFirstRunFlow() async throws {
        let unlocker = FakeUnlocker()
        let lock = makeLock(unlocker, setupDone: false)
        lock.scenePhaseChanged(.active)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 0, "no Face ID sheet in front of the first-run flow")
        XCTAssertFalse(lock.covered)
        XCTAssertTrue(lock.waitingForSetup)
        // A login in the first-run flow does not wait and does not ask.
        let auth = FakeAuthenticator()
        let secrets = try await gate(lock, auth).secrets(for: .unset, typed: nil)
        XCTAssertEqual(secrets.password, "saved")
        XCTAssertEqual(auth.calls, 0)
        lock.setupFinished(sceneActive: true)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 1)
        XCTAssertFalse(lock.isLocked)
        XCTAssertNotNil(lock.context)
    }

    func testFinishedSetupInTheBackgroundAsksWhenActive() async {
        let unlocker = FakeUnlocker()
        let lock = makeLock(unlocker, setupDone: false)
        XCTAssertTrue(lock.store.isOpen, "logins in the first-run flow act as with the lock off")
        lock.setupFinished(sceneActive: false)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 0)
        XCTAssertTrue(lock.covered)
        // Review N-b: from the end of the first-run flow to the unlock, a login must still ask.
        XCTAssertFalse(lock.store.isOpen)
        XCTAssertTrue(AppLock.loginRequired(on: true, store: lock.store))
        lock.scenePhaseChanged(.active)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 1)
    }

    func testInactiveAloneCoversButDoesNotLock() {
        let lock = makeLock(on: false, FakeUnlocker())
        lock.scenePhaseChanged(.inactive)
        XCTAssertTrue(lock.covered)
        XCTAssertFalse(lock.isLocked)
        lock.scenePhaseChanged(.active)
        XCTAssertFalse(lock.covered)
    }

    func testLockDropsTheContext() async {
        let lock = makeLock(FakeUnlocker())
        await lock.unlock()
        XCTAssertNotNil(lock.context)
        XCTAssertTrue(lock.store.isOpen)
        lock.lock()
        XCTAssertNil(lock.context)
        XCTAssertFalse(lock.store.isOpen)
        XCTAssertTrue(lock.isLocked)
    }

    func testCanceledUnlockStaysLockedAndDoesNotAskAgainByItself() async {
        let unlocker = FakeUnlocker(result: .canceled)
        let lock = makeLock(unlocker)
        lock.scenePhaseChanged(.active)
        await settle(lock)
        // The prompt's own dismissal makes the scene active again; that must not ask a second time.
        lock.scenePhaseChanged(.inactive)
        lock.scenePhaseChanged(.active)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 1)
        XCTAssertTrue(lock.isLocked)
        XCTAssertNil(lock.failure)
    }

    func testPhoneWithNoPasscodeOpensWithoutAContext() async {
        let lock = makeLock(FakeUnlocker(result: .noPasscode))
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)
        XCTAssertNil(lock.context)
        XCTAssertTrue(lock.store.isOpen, "a login does not ask again for a check that cannot pass")
    }

    // MARK: Logins and approvals after the unlock

    func testLoginAfterUnlockAsksNothing() async throws {
        let unlocker = FakeUnlocker()
        let lock = makeLock(unlocker)
        await lock.unlock()
        let auth = FakeAuthenticator(result: .canceled)
        var seen: [LAContext?] = []
        let gate = gate(lock, auth) { seen.append($0) }
        let secrets = try await gate.secrets(for: .unset, typed: nil)
        _ = try await gate.secrets(for: .unset, typed: nil)
        XCTAssertEqual(auth.calls, 0)
        XCTAssertEqual(unlocker.calls, 1)
        XCTAssertEqual(secrets.password, "saved")
        XCTAssertEqual(seen.count, 2)
        XCTAssertTrue(seen.allSatisfy { $0 === lock.context }, "the Secure Enclave key gets the app context")
    }

    func testLoginBehindTheCoverWaitsForTheUnlock() async throws {
        let unlocker = FakeUnlocker()
        let lock = makeLock(unlocker)
        let auth = FakeAuthenticator()
        let gate = gate(lock, auth)
        let login = Task { try await gate.secrets(for: .unset, typed: nil) }
        await settle(lock)
        await lock.unlock()
        let secrets = try await login.value
        XCTAssertEqual(secrets.password, "saved")
        XCTAssertEqual(auth.calls, 0)
        XCTAssertEqual(unlocker.calls, 1)
    }

    func testApprovalAfterUnlockAsksNothing() async throws {
        let lock = makeLock(FakeUnlocker())
        await lock.unlock()
        var prompts = 0
        let app = try XCTUnwrap(lock.context)
        let keyAccess = KeySignAccess(evaluate: { context, _, _ in if context !== app { prompts += 1 } })
        let (context, shared) = try await keyAccess.context(for: try access(), app: lock.context, reason: "Approve")
        _ = try await keyAccess.context(for: try access(), app: lock.context, reason: "Approve")
        XCTAssertEqual(prompts, 0)
        XCTAssertTrue(shared)
        XCTAssertTrue(context === app)
    }

    /// A passcode unlock cannot open a `.biometryCurrentSet` key: that one key asks for itself.
    func testKeyTheAppContextCannotOpenAsksForItself() async throws {
        let lock = makeLock(FakeUnlocker())
        await lock.unlock()
        let app = try XCTUnwrap(lock.context)
        var prompts = 0
        let keyAccess = KeySignAccess(evaluate: { context, _, _ in
            if context === app { throw LAError(.notInteractive) }
            prompts += 1
        })
        let (context, shared) = try await keyAccess.context(for: try access(), app: app, reason: "Approve")
        XCTAssertEqual(prompts, 1)
        XCTAssertFalse(shared)
        XCTAssertFalse(context === app)
    }

    func testLockOffEachOperationAsksAsBefore() async throws {
        let unlocker = FakeUnlocker()
        let lock = makeLock(on: false, unlocker)
        XCTAssertFalse(lock.isLocked)
        XCTAssertTrue(lock.hasUnlocked)
        lock.scenePhaseChanged(.active)
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 0)
        let app = await lock.contextWhenUnlocked()
        XCTAssertNil(app)
        var prompts = 0
        let keyAccess = KeySignAccess(evaluate: { _, _, _ in prompts += 1 })
        _ = try await keyAccess.context(for: try access(), app: app, reason: "Approve")
        _ = try await keyAccess.context(for: try access(), app: app, reason: "Approve")
        XCTAssertEqual(prompts, 2)
        var seen: [LAContext?] = []
        _ = try await gate(lock, on: false, FakeAuthenticator()) { seen.append($0) }.secrets(for: .unset, typed: nil)
        XCTAssertEqual(seen.count, 1)
        XCTAssertNil(seen[0], "with the lock off the Secure Enclave key asks for itself")
    }

    func testCanceledKeyPromptIsACancel() async throws {
        let keyAccess = KeySignAccess(evaluate: { _, _, _ in throw LAError(.userCancel) })
        do {
            _ = try await keyAccess.context(for: try access(), app: nil, reason: "Approve")
            XCTFail("Expected a cancel")
        } catch {
            XCTAssertEqual(error as? LoginGate.Failure, .canceled)
        }
    }

    // MARK: About me

    func testAboutMeAsksOnEachOpen() async {
        let auth = FakeAuthenticator()
        let page = PageGate(reason: "Open About me", authenticator: auth)
        XCTAssertEqual(page.state, .checking)
        await page.check()
        XCTAssertEqual(page.state, .open)
        XCTAssertEqual(auth.calls, 1)
        await page.check()
        XCTAssertEqual(auth.calls, 1, "an open page does not ask again")
        page.close()
        await page.check()
        XCTAssertEqual(auth.calls, 2)
        // A new page, as each presentation makes, asks once too.
        let next = PageGate(reason: "Open About me", authenticator: auth)
        await next.check()
        XCTAssertEqual(auth.calls, 3)
    }

    func testAboutMeIgnoresTheAppContext() async {
        let lock = makeLock(FakeUnlocker())
        await lock.unlock()
        let auth = FakeAuthenticator()
        await PageGate(reason: "Open About me", authenticator: auth).check()
        XCTAssertEqual(auth.calls, 1)
    }

    func testAboutMeFailureLocksWithRetry() async {
        let auth = FakeAuthenticator(result: .canceled)
        let page = PageGate(reason: "Open About me", authenticator: auth)
        await page.check()
        XCTAssertEqual(page.state, .locked)
        auth.result = nil
        await page.check()
        XCTAssertEqual(page.state, .open)
    }

    /// Review N7: no content before the check passes, in every state but `.open`.
    func testAboutMeShowsNothingBeforeTheCheckPasses() async {
        let auth = FakeAuthenticator(result: .failed)
        let page = PageGate(reason: "Open About me", authenticator: auth)
        XCTAssertFalse(page.showsContent, "checking")
        await page.check()
        XCTAssertEqual(page.state, .locked)
        XCTAssertFalse(page.showsContent, "locked")
        auth.result = nil
        await page.check()
        XCTAssertTrue(page.showsContent, "open")
        page.close()
        XCTAssertFalse(page.showsContent, "closed")
    }

    /// Review N4: a lock of the app closes About me, and the unlock asks for it again.
    func testAboutMeAsksAgainAfterAnAppLock() async {
        let auth = FakeAuthenticator()
        let page = PageGate(reason: "Open About me", authenticator: auth)
        await page.check()
        XCTAssertEqual(auth.calls, 1)
        await page.appLockChanged(locked: true)
        XCTAssertFalse(page.showsContent)
        XCTAssertEqual(auth.calls, 1, "no prompt behind the cover")
        await page.appLockChanged(locked: false)
        XCTAssertEqual(auth.calls, 2)
        XCTAssertTrue(page.showsContent)
    }

    // MARK: The fallback after a signature (BridgeLink.signed, EnclaveKey.unlock)

    private struct SignFailed: Error {}

    func testSignatureThatFailsWithTheAppContextAsksOnce() async throws {
        let lock = makeLock(FakeUnlocker())
        await lock.unlock()
        let app = try XCTUnwrap(lock.context)
        var prompts = 0
        var signedWith: [LAContext] = []
        let keyAccess = KeySignAccess(evaluate: { context, _, _ in if context !== app { prompts += 1 } })
        let result = try await keyAccess.run(for: try access(), app: app, reason: "Approve") { context -> String in
            signedWith.append(context)
            if context === app { throw SignFailed() }
            return "signed"
        }
        XCTAssertEqual(result, "signed")
        XCTAssertEqual(prompts, 1)
        XCTAssertEqual(signedWith.count, 2)
        XCTAssertFalse(signedWith[1] === app)
    }

    func testSignatureWithTheAppContextAsksNothing() async throws {
        let lock = makeLock(FakeUnlocker())
        await lock.unlock()
        let app = try XCTUnwrap(lock.context)
        var prompts = 0
        let keyAccess = KeySignAccess(evaluate: { context, _, _ in if context !== app { prompts += 1 } })
        let result = try await keyAccess.run(for: try access(), app: app, reason: "Approve") { _ in "signed" }
        XCTAssertEqual(result, "signed")
        XCTAssertEqual(prompts, 0)
    }

    /// A key that fails with its own prompt (a reset of Face ID) is not asked a second time.
    func testSignatureThatFailsWithItsOwnPromptIsNotRetried() async throws {
        var prompts = 0
        var signatures = 0
        let keyAccess = KeySignAccess(evaluate: { _, _, _ in prompts += 1 })
        do {
            _ = try await keyAccess.run(for: try access(), app: nil, reason: "Log in") { _ -> String in
                signatures += 1
                throw LoginGate.Failure.enclaveKeyLocked
            }
            XCTFail("Expected the failure")
        } catch {
            XCTAssertEqual(error as? LoginGate.Failure, .enclaveKeyLocked)
        }
        XCTAssertEqual(prompts, 1)
        XCTAssertEqual(signatures, 1)
    }

    /// Review N5: the gate reads the context and the decision once. A stale `isRequired` that says
    /// "ask" does not bring the prompt back when the app state says the unlock stands in.
    func testGateReadsTheAppStateOnce() async throws {
        let auth = FakeAuthenticator()
        let context = LAContext()
        var seen: [LAContext?] = []
        let gate = LoginGate(
            isRequired: { true },
            authenticator: auth,
            readKey: { nil },
            readSavedPassword: { _ in "saved" },
            unlockEnclaveKey: { _, context in seen.append(context); return nil },
            appState: { (context, false) }
        )
        _ = try await gate.secrets(for: .unset, typed: nil)
        XCTAssertEqual(auth.calls, 0)
        XCTAssertTrue(seen.first ?? nil === context)
    }

    // MARK: The switch

    func testLocksDefaultToOffAndCanBeSetIndependently() throws {
        let name = "AppLockTests.migration"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertFalse(AppLock.isEnabled(defaults, domain: name))
        XCTAssertFalse(AppLock.aboutMeEnabled(defaults, domain: name))
        defaults.set(true, forKey: SettingsKey.requireFaceID)
        XCTAssertTrue(AppLock.isEnabled(defaults, domain: name))
        XCTAssertFalse(AppLock.aboutMeEnabled(defaults, domain: name))
        defaults.set(true, forKey: SettingsKey.aboutMeFaceID)
        defaults.set(false, forKey: SettingsKey.requireFaceID)
        XCTAssertFalse(AppLock.isEnabled(defaults, domain: name))
        XCTAssertTrue(AppLock.aboutMeEnabled(defaults, domain: name))
    }

    func testAboutMeWithoutPageLockNeverPrompts() async {
        let auth = FakeAuthenticator()
        let page = PageGate(reason: "Open About me", required: false, authenticator: auth)
        XCTAssertTrue(page.showsContent)
        await page.check()
        page.close()
        await page.appLockChanged(locked: false)
        XCTAssertTrue(page.showsContent)
        XCTAssertEqual(auth.calls, 0)
    }

    func testALaunchArgumentCannotTurnTheLockOff() throws {
        let name = "AppLockTests.argument"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let launch = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defer {
            defaults.removePersistentDomain(forName: name)
            defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            defaults.setVolatileDomain(launch, forName: UserDefaults.argumentDomain)
        }
        var arguments = launch
        arguments[SettingsKey.requireFaceID] = false
        arguments[SettingsKey.aboutMeFaceID] = false
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        XCTAssertEqual(defaults.object(forKey: SettingsKey.requireFaceID) as? Bool, false, "a plain read sees the argument")
        XCTAssertFalse(AppLock.isEnabled(defaults, domain: name))
        defaults.set(true, forKey: SettingsKey.aboutMeFaceID)
        XCTAssertTrue(AppLock.aboutMeEnabled(defaults, domain: name))
        defaults.set(true, forKey: SettingsKey.requireFaceID)
        XCTAssertTrue(AppLock.isEnabled(defaults, domain: name), "saved on wins over the argument")
    }

    func testTurningTheLockOnIsTheUnlock() async throws {
        let unlocker = FakeUnlocker()
        let lock = makeLock(on: false, unlocker)
        try await lock.turnOn(reason: "Lock Kessik with Face ID")
        XCTAssertEqual(unlocker.calls, 1)
        XCTAssertNotNil(lock.context)
        lock.turnedOff()
        XCTAssertNil(lock.context)
    }

    func testSwitchNote() {
        XCTAssertTrue(SecuritySection.note(lockOn: true, home: true).contains("About me"))
        XCTAssertFalse(SecuritySection.note(lockOn: true, home: false).contains("About me"))
        XCTAssertFalse(SecuritySection.note(lockOn: false, home: false).contains("approval"))
    }
}
