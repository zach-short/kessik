import SwiftUI
import LocalAuthentication

extension SettingsKey {
    /// Set once item 132 turned the app lock on for an install where the old Face ID switch was off.
    static let appLockMigrated = "appLockMigrated"
}

/// Proves that the person holding the phone owns it and gives the context that the proof made.
/// Tests inject their own.
protocol AppUnlocker {
    /// Returns the passed context. Throws `LoginGate.Failure` when the check is canceled or fails.
    func unlock(reason: String) async throws -> LAContext
}

/// Face ID, with the device passcode as the fallback (`.deviceOwnerAuthentication`).
struct DeviceOwnerUnlocker: AppUnlocker {
    func unlock(reason: String) async throws -> LAContext {
        let context = LAContext()
        do {
            guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) else {
                throw LoginGate.Failure.failed
            }
        } catch {
            throw LoginGate.Failure(error)
        }
        // From here the context never shows a prompt. A key that the context cannot open (a passcode
        // unlock cannot open a `.biometryCurrentSet` key) fails at once, and the caller then asks for
        // that one key with its own Face ID prompt.
        context.interactionNotAllowed = true
        return context
    }
}

/// The app lock (item 132). The app locks on a cold launch, and when it comes back after more than
/// five minutes in the background. One unlock gives one `LAContext`, held in memory only and dropped
/// at each lock. The SSH login gate, the Secure Enclave login key and the approval key use that
/// context and show no prompt of their own while it is valid. About me asks again, with its own
/// fresh context, each time it opens. With the lock off in Settings, nothing here runs and each
/// key asks for itself, as before.
@MainActor
@Observable
final class AppLock {
    /// Made after the settings are restored and migrated (see `KessikApp.init`). A new install waits
    /// for the first-run flow before it asks.
    static let shared = AppLock(setupDone: saved(SettingsKey.onboardingDone, .standard,
                                                 domain: Bundle.main.bundleIdentifier) as? Bool ?? false,
                                store: sharedStore)
    /// The context store of `shared`, readable from any thread: the login gate runs off the main actor.
    nonisolated static let sharedStore = ContextStore()

    /// A trip away of this length or less (to copy a code, to answer a message) does not lock the app.
    static let awayLimit: TimeInterval = 5 * 60

    /// True while the app asks for Face ID before it shows anything.
    private(set) var isLocked: Bool
    /// True while the unlock prompt is on screen.
    private(set) var unlocking = false
    /// The calm sentence of the last failed unlock. A cancel sets none.
    private(set) var failure: String?
    /// True once this launch was unlocked, or when the lock is off. Until then the app shows no content
    /// at all, so nothing logs in or asks for a key before the unlock.
    private(set) var hasUnlocked: Bool
    /// True while the scene is not active. The cover then hides the content, also in the app switcher.
    private(set) var inactive = false

    /// True on a new install until the first-run flow is finished. The lock is on, but it neither covers
    /// nor asks yet, so the first-run flow shows with no Face ID sheet in front of it. Logins in that
    /// flow do not wait for an unlock.
    private(set) var waitingForSetup: Bool
    /// Counts the locks. About me watches it and asks again after each one.
    private(set) var lockCount = 0

    /// The cover is on screen: while locked, and while the app is inactive or in the background.
    var covered: Bool { (isLocked && !waitingForSetup) || inactive }

    /// A login or a key must wait: the lock is on, the app is locked, and the first-run flow is done.
    private var blocked: Bool { isLocked && !waitingForSetup && isOn() }

    @ObservationIgnored private let isOn: () -> Bool
    @ObservationIgnored private let unlocker: AppUnlocker
    /// Seconds on a clock that counts sleep and ignores the wall clock, or nil when it cannot be read.
    @ObservationIgnored private let now: () -> TimeInterval?
    /// When the app went to the background, on `now`. Nil while in the foreground.
    @ObservationIgnored private var leftAt: TimeInterval?
    /// True from the background to the next active scene, also when `now` could not be read.
    @ObservationIgnored private var away = false
    /// True after a cold launch or a lock: the next time the scene is active, the unlock prompt shows
    /// by itself. A canceled prompt clears it, so the cover waits for the Unlock button.
    @ObservationIgnored private var promptWhenActive: Bool
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []
    /// The unlock that the last active scene started. Tests wait for it.
    @ObservationIgnored private(set) var pendingUnlock: Task<Void, Never>?
    /// The context, readable from any thread.
    nonisolated let store: ContextStore

    /// `setupDone` is false on a new install until the first-run flow ends; `setupFinished()` then
    /// starts the lock.
    init(isOn: @escaping () -> Bool = AppLock.isEnabled, unlocker: AppUnlocker = DeviceOwnerUnlocker(),
         now: @escaping () -> TimeInterval? = AppLock.monotonicNow, setupDone: Bool = true,
         store: ContextStore = ContextStore()) {
        self.store = store
        self.isOn = isOn
        self.unlocker = unlocker
        self.now = now
        let on = isOn()
        isLocked = on
        hasUnlocked = !on
        promptWhenActive = on
        waitingForSetup = on && !setupDone
        // Until the first-run flow ends, a login asks as with the lock off: the open store makes
        // `isRequired` false, and the empty context makes each key ask for itself.
        if waitingForSetup { store.set(nil, open: true) }
    }

    /// Seconds since boot on `CLOCK_MONOTONIC_RAW`, which keeps counting while the phone sleeps and does
    /// not move when the time of day is changed. Nil when the clock cannot be read.
    nonisolated static func monotonicNow() -> TimeInterval? {
        let nanoseconds = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        return nanoseconds == 0 ? nil : TimeInterval(nanoseconds) / 1_000_000_000
    }

    /// True when the time away locks the app: more than `awayLimit`, a clock that went back, or a
    /// clock that could not be read at either end.
    nonisolated static func shouldLock(leftAt: TimeInterval?, now: TimeInterval?) -> Bool {
        guard let leftAt, let now, now >= leftAt else { return true }
        return now - leftAt > awayLimit
    }

    /// The context of the last unlock, or nil while locked, with the lock off, or after a lock.
    nonisolated var context: LAContext? { store.value }

    /// The Settings switch. On by default, also before the migration has run.
    nonisolated static func isEnabled() -> Bool { isEnabled(.standard, domain: Bundle.main.bundleIdentifier) }

    nonisolated static func isEnabled(_ defaults: UserDefaults, domain: String?) -> Bool {
        saved(SettingsKey.requireFaceID, defaults, domain: domain) as? Bool ?? true
    }

    /// The value of `key` as the app saved it, or nil. Every decision of the lock reads through here:
    /// a plain read of `UserDefaults` also reads the launch arguments, which win over saved values, so
    /// `-requireFaceID "<false/>"` would turn the lock off.
    nonisolated static func saved(_ key: String, _ defaults: UserDefaults, domain: String?) -> Any? {
        guard let domain else { return nil }
        return defaults.persistentDomain(forName: domain)?[key]
    }

    /// Turns the lock on once for an install made before item 132, where the old "Require Face ID to
    /// log in" switch was off. Later launches skip it, so the owner can turn the lock off for good.
    nonisolated static func migrate(_ defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: SettingsKey.appLockMigrated) else { return }
        defaults.set(true, forKey: SettingsKey.requireFaceID)
        defaults.set(true, forKey: SettingsKey.appLockMigrated)
    }

    /// Follows the scene. Background notes the time; active locks after more than `awayLimit` away,
    /// and then asks for Face ID once.
    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            if !away {
                away = true
                leftAt = now()
            }
            inactive = true
        case .inactive:
            inactive = true
        case .active:
            if away, Self.shouldLock(leftAt: leftAt, now: now()) { lock() }
            away = false
            leftAt = nil
            inactive = false
            if promptWhenActive && !waitingForSetup { pendingUnlock = Task { await unlock() } }
        @unknown default:
            inactive = true
        }
    }

    /// Asks for Face ID, with the passcode as the fallback, and keeps the context it gives.
    func unlock() async {
        guard !waitingForSetup else { return }
        promptWhenActive = false
        guard isOn() else { open(with: nil); return }
        guard isLocked, !unlocking else { return }
        unlocking = true
        failure = nil
        defer { unlocking = false }
        do {
            open(with: try await unlocker.unlock(reason: "Unlock Kessik"))
        } catch LoginGate.Failure.canceled {
            // The cover stays, with its Unlock button.
        } catch LoginGate.Failure.noPasscode {
            // A phone with no passcode cannot prove its owner, so the lock cannot work. The app opens
            // with no context: each key then asks for itself, as with the lock off.
            open(with: nil)
        } catch {
            failure = error.localizedDescription
        }
    }

    /// Locks the app and drops the context. The next active scene asks for Face ID.
    func lock() {
        guard !waitingForSetup else { return }
        drop()
        guard isOn() else { return }
        isLocked = true
        promptWhenActive = true
        lockCount += 1
    }

    /// The first-run flow ended (or was never needed). The lock starts: it covers the app and, when
    /// the scene is active, asks for Face ID.
    func setupFinished(sceneActive: Bool) {
        guard waitingForSetup else { return }
        waitingForSetup = false
        guard isOn() else { return }
        store.set(nil, open: false)
        if sceneActive && promptWhenActive { pendingUnlock = Task { await unlock() } }
    }

    /// Settings turned the lock on. The prompt that turns it on is the unlock, so the next login asks
    /// nothing. Throws when the check fails; the switch then stays off.
    func turnOn(reason: String) async throws {
        open(with: try await unlocker.unlock(reason: reason))
    }

    /// Settings turned the lock off. The context goes, and each key asks for itself again.
    func turnedOff() {
        drop()
        open(with: nil)
    }

    /// The context for a login or a key. With the lock on, it waits until the app is unlocked, so a
    /// login that starts behind the cover shows no prompt of its own. Nil with the lock off.
    func contextWhenUnlocked() async -> LAContext? {
        await loginState().context
    }

    /// The context and whether a login must still ask for Face ID, read in one step after any wait,
    /// so a lock cannot fall between the two reads.
    func loginState() async -> (context: LAContext?, required: Bool) {
        guard isOn() else { return (nil, false) }
        while blocked {
            await withCheckedContinuation { waiters.append($0) }
        }
        return (context, Self.loginRequired(on: isOn(), store: store))
    }

    /// The rule of `LoginGate.live.isRequired`: the lock is on and nothing has opened it.
    nonisolated static func loginRequired(on: Bool, store: ContextStore) -> Bool {
        on && !store.isOpen
    }

    private func open(with context: LAContext?) {
        store.set(context, open: true)
        isLocked = false
        hasUnlocked = true
        waitingForSetup = false
        failure = nil
        let waiting = waiters
        waiters = []
        waiting.forEach { $0.resume() }
    }

    private func drop() {
        store.value?.invalidate()
        store.set(nil, open: false)
    }

    /// The context behind a lock, so threads other than the main one can read it.
    final class ContextStore: @unchecked Sendable {
        private let lock = NSLock()
        private var context: LAContext?
        private var open = false

        var value: LAContext? {
            lock.withLock { context }
        }

        /// True from an unlock to the next lock. It is also true with no context, on a phone with no
        /// passcode, where no check can prove the owner.
        var isOpen: Bool {
            lock.withLock { open }
        }

        func set(_ newContext: LAContext?, open newOpen: Bool) {
            lock.withLock {
                context = newContext
                open = newOpen
            }
        }
    }
}

/// Opens a Secure Enclave key for signing. With a valid app context it checks the key on that context,
/// which never prompts: a context that passed Face ID opens the key at once. When the check fails (a
/// passcode unlock, or no app context), the key asks for Face ID itself on a fresh context, as before
/// item 132. Tests inject `evaluate`.
struct KeySignAccess {
    /// Evaluates the key's access control for a signature on the context. The live one is
    /// `evaluateAccessControl(_:operation:localizedReason:)`.
    var evaluate: (LAContext, SecAccessControl, String) async throws -> Void = KeySignAccess.evaluateLive
    var makeContext: () -> LAContext = LAContext.init

    /// The context to sign with, and whether it is the app context.
    func context(for access: SecAccessControl, app: LAContext?, reason: String) async throws -> (LAContext, shared: Bool) {
        if let app, (try? await evaluate(app, access, reason)) != nil {
            return (app, true)
        }
        return (try await prompt(for: access, reason: reason), false)
    }

    /// Runs `body` (a signature) with the context from `context(for:app:reason:)`. When the app context
    /// passed the check but `body` still fails with it, `body` runs once more on a context from the
    /// key's own prompt. A failure with a context of its own is not retried.
    func run<T>(for access: SecAccessControl, app: LAContext?, reason: String,
                _ body: (LAContext) throws -> T) async throws -> T {
        let (context, shared) = try await self.context(for: access, app: app, reason: reason)
        do {
            return try body(context)
        } catch where shared {
            return try body(try await prompt(for: access, reason: reason))
        }
    }

    /// One Face ID prompt for this key on a fresh context.
    func prompt(for access: SecAccessControl, reason: String) async throws -> LAContext {
        let context = makeContext()
        do {
            try await evaluate(context, access, reason)
        } catch {
            throw LoginGate.Failure(error)
        }
        return context
    }

    static func evaluateLive(_ context: LAContext, _ access: SecAccessControl, _ reason: String) async throws {
        guard try await context.evaluateAccessControl(access, operation: .useKeySign, localizedReason: reason) else {
            throw LoginGate.Failure.failed
        }
    }
}

/// A page that asks for Face ID each time it opens, with a fresh context and not the app context
/// (item 132: About me). Until the check passes, the page shows a locked state and none of its content.
@MainActor
@Observable
final class PageGate {
    enum State: Equatable { case checking, open, locked }

    private(set) var state: State = .checking
    @ObservationIgnored private let authenticator: Authenticator
    @ObservationIgnored private let reason: String

    init(reason: String, authenticator: Authenticator = DeviceOwnerAuthenticator()) {
        self.reason = reason
        self.authenticator = authenticator
    }

    /// One check. A failed or canceled check leaves the page locked, with a retry.
    func check() async {
        guard state != .open else { return }
        state = .checking
        do {
            try await authenticator.authenticate(reason: reason)
            state = .open
        } catch {
            state = .locked
        }
    }

    /// The page closed: the next open asks again.
    func close() {
        state = .checking
    }

    /// The one decision of the page: its content shows, and is read, only after a check passed.
    var showsContent: Bool { state == .open }

    /// The app locked or unlocked. A lock hides the page at once; the unlock that follows asks for
    /// the page again, so About me never opens on the app unlock alone.
    func appLockChanged(locked: Bool) async {
        if locked {
            close()
        } else {
            await check()
        }
    }
}

/// The plain cover. It hides all content while the app is locked, inactive or in the background, so
/// the app switcher snapshot shows it too. It sits in its own window above every sheet.
struct LockCoverView: View {
    let lock: AppLock
    @AppStorage(SettingsKey.appearance) private var appearance = AppAppearance.dark

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Theme.Space.m) {
                Image(systemName: "lock.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                if lock.isLocked && !lock.unlocking && !lock.inactive {
                    if let failure = lock.failure {
                        Text(verbatim: failure)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    Button("Unlock") { Task { await lock.unlock() } }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(Theme.Space.l)
        }
        .preferredColorScheme(appearance.colorScheme)
        .tint(Theme.accent)
    }
}

/// Shows the cover in a window above the app's own window, so it covers sheets and full-screen
/// covers as well. When no scene is connected yet, it does nothing; the root view draws the cover too,
/// and each change of the scene calls this again.
@MainActor
enum LockWindow {
    private static var window: UIWindow?

    static func show(_ shown: Bool, lock: AppLock) {
        if shown {
            guard window == nil, let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first else { return }
            let cover = UIWindow(windowScene: scene)
            cover.windowLevel = .alert + 1
            let host = UIHostingController(rootView: LockCoverView(lock: lock))
            host.view.backgroundColor = .clear
            cover.rootViewController = host
            cover.isHidden = false
            window = cover
        } else {
            window?.isHidden = true
            window = nil
        }
    }
}
