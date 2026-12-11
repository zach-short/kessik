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

    /// A clock the test moves by hand.
    private final class Clock {
        var now = Date(timeIntervalSince1970: 1_000_000)
    }

    private func makeLock(on: Bool = true, _ unlocker: FakeUnlocker, _ clock: Clock = Clock()) -> AppLock {
        AppLock(isOn: { on }, unlocker: unlocker, now: { clock.now })
    }

    /// Waits for the unlock task that an active scene starts, and lets other tasks run.
    private func settle(_ lock: AppLock? = nil) async {
        await lock?.pendingUnlock?.value
        for _ in 0..<20 { await Task.yield() }
    }

    /// A login gate wired as `LoginGate.live` is, on this lock.
    private func gate(_ lock: AppLock, on: Bool = true, _ authenticator: FakeAuthenticator,
                      enclaveContexts: @escaping (LAContext?) -> Void = { _ in }) -> LoginGate {
        let store = lock.store
        return LoginGate(
            isRequired: { on && !store.isOpen },
            authenticator: authenticator,
            readKey: { nil },
            readSavedPassword: { _ in "saved" },
            usesEnclaveKey: { false },
            unlockEnclaveKey: { _, context in enclaveContexts(context); return nil },
            appContext: { await lock.contextWhenUnlocked() }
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
        clock.now += 4 * 60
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
        clock.now += 6 * 60
        lock.scenePhaseChanged(.active)
        XCTAssertTrue(lock.isLocked)
        XCTAssertNil(lock.context, "the lock drops the old context at once")
        await settle(lock)
        XCTAssertEqual(unlocker.calls, 2)
        XCTAssertFalse(lock.isLocked)
        XCTAssertFalse(lock.context === first)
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

    // MARK: The switch

    func testMigrationTurnsTheLockOnOnce() throws {
        let name = "AppLockTests.migration"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertTrue(AppLock.isEnabled(defaults), "on by default")
        defaults.set(false, forKey: SettingsKey.requireFaceID)
        XCTAssertFalse(AppLock.isEnabled(defaults))
        AppLock.migrate(defaults)
        XCTAssertTrue(AppLock.isEnabled(defaults))
        // The owner turns it off after the migration; later launches keep it off.
        defaults.set(false, forKey: SettingsKey.requireFaceID)
        AppLock.migrate(defaults)
        XCTAssertFalse(AppLock.isEnabled(defaults))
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
