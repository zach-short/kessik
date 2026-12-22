import SwiftUI
import LocalAuthentication

extension SettingsKey {
    static let aboutMeFaceID = "aboutMeFaceID"
}

protocol AppUnlocker {
    func unlock(reason: String) async throws -> LAContext
}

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
/// context and show no prompt of their own while it is valid. When enabled, About me asks again with its own
/// fresh context, each time it opens. With the lock off in Settings, nothing here runs and each
/// key asks for itself, as before.
@MainActor
@Observable
final class AppLock {
    /// Made after the settings are restored (see `KessikApp.init`). A new install waits
    /// for the first-run flow before it asks.
    static let shared = AppLock(setupDone: saved(SettingsKey.onboardingDone, .standard,
                                                 domain: Bundle.main.bundleIdentifier) as? Bool ?? false,
                                store: sharedStore)
    nonisolated static let sharedStore = ContextStore()

    static let awayLimit: TimeInterval = 5 * 60

    private(set) var isLocked: Bool
    private(set) var unlocking = false
    private(set) var failure: String?
    /// True once this launch was unlocked, or when the lock is off. Until then the app shows no content
    /// at all, so nothing logs in or asks for a key before the unlock.
    private(set) var hasUnlocked: Bool
    private(set) var inactive = false

    private(set) var waitingForSetup: Bool
    private(set) var lockCount = 0

    var covered: Bool { (isLocked && !waitingForSetup) || inactive }

    private var blocked: Bool { isLocked && !waitingForSetup && isOn() }

    @ObservationIgnored private let isOn: () -> Bool
    @ObservationIgnored private let unlocker: AppUnlocker
    @ObservationIgnored private let now: () -> TimeInterval?
    @ObservationIgnored private var leftAt: TimeInterval?
    /// True from the background to the next active scene, also when `now` could not be read.
    @ObservationIgnored private var away = false
    @ObservationIgnored private var promptWhenActive: Bool
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private(set) var pendingUnlock: Task<Void, Never>?
    nonisolated let store: ContextStore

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
        if waitingForSetup { store.set(nil, open: true) }
    }

    /// Seconds since boot on `CLOCK_MONOTONIC_RAW`, which keeps counting while the phone sleeps and does
    /// not move when the time of day is changed. Nil when the clock cannot be read.
    nonisolated static func monotonicNow() -> TimeInterval? {
        let nanoseconds = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        return nanoseconds == 0 ? nil : TimeInterval(nanoseconds) / 1_000_000_000
    }

    nonisolated static func shouldLock(leftAt: TimeInterval?, now: TimeInterval?) -> Bool {
        guard let leftAt, let now, now >= leftAt else { return true }
        return now - leftAt > awayLimit
    }

    nonisolated var context: LAContext? { store.value }

    nonisolated static func isEnabled() -> Bool { isEnabled(.standard, domain: Bundle.main.bundleIdentifier) }

    nonisolated static func isEnabled(_ defaults: UserDefaults, domain: String?) -> Bool {
        saved(SettingsKey.requireFaceID, defaults, domain: domain) as? Bool ?? false
    }

    nonisolated static func aboutMeEnabled(_ defaults: UserDefaults = .standard,
                                           domain: String? = Bundle.main.bundleIdentifier) -> Bool {
        saved(SettingsKey.aboutMeFaceID, defaults, domain: domain) as? Bool ?? false
    }

    /// The value of `key` as the app saved it, or nil. Every decision of the lock reads through here:
    /// a plain read of `UserDefaults` also reads the launch arguments, which win over saved values, so
    /// `-requireFaceID "<false/>"` would turn the lock off.
    nonisolated static func saved(_ key: String, _ defaults: UserDefaults, domain: String?) -> Any? {
        guard let domain else { return nil }
        return defaults.persistentDomain(forName: domain)?[key]
    }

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
        } catch LoginGate.Failure.noPasscode {
            // A phone with no passcode cannot prove its owner, so the lock cannot work. The app opens
            // with no context: each key then asks for itself, as with the lock off.
            open(with: nil)
        } catch {
            failure = error.localizedDescription
        }
    }

    func lock() {
        guard !waitingForSetup else { return }
        drop()
        guard isOn() else { return }
        isLocked = true
        promptWhenActive = true
        lockCount += 1
    }

    func setupFinished(sceneActive: Bool) {
        guard waitingForSetup else { return }
        waitingForSetup = false
        guard isOn() else { return }
        store.set(nil, open: false)
        if sceneActive && promptWhenActive { pendingUnlock = Task { await unlock() } }
    }

    func turnOn(reason: String) async throws {
        open(with: try await unlocker.unlock(reason: reason))
    }

    func turnedOff() {
        drop()
        open(with: nil)
    }

    func contextWhenUnlocked() async -> LAContext? {
        await loginState().context
    }

    func loginState() async -> (context: LAContext?, required: Bool) {
        guard isOn() else { return (nil, false) }
        while blocked {
            await withCheckedContinuation { waiters.append($0) }
        }
        return (context, Self.loginRequired(on: isOn(), store: store))
    }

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

    final class ContextStore: @unchecked Sendable {
        private let lock = NSLock()
        private var context: LAContext?
        private var open = false

        var value: LAContext? {
            lock.withLock { context }
        }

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

struct KeySignAccess {
    var evaluate: (LAContext, SecAccessControl, String) async throws -> Void = KeySignAccess.evaluateLive
    var makeContext: () -> LAContext = LAContext.init

    func context(for access: SecAccessControl, app: LAContext?, reason: String) async throws -> (LAContext, shared: Bool) {
        if let app, (try? await evaluate(app, access, reason)) != nil {
            return (app, true)
        }
        return (try await prompt(for: access, reason: reason), false)
    }

    func run<T>(for access: SecAccessControl, app: LAContext?, reason: String,
                _ body: (LAContext) throws -> T) async throws -> T {
        let (context, shared) = try await self.context(for: access, app: app, reason: reason)
        do {
            return try body(context)
        } catch where shared {
            return try body(try await prompt(for: access, reason: reason))
        }
    }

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

@MainActor
@Observable
final class PageGate {
    enum State: Equatable { case checking, open, locked }

    private(set) var state: State = .checking
    @ObservationIgnored private let authenticator: Authenticator
    @ObservationIgnored private let reason: String

    private let required: Bool

    init(reason: String, required: Bool = true, authenticator: Authenticator = DeviceOwnerAuthenticator()) {
        self.required = required
        state = required ? .checking : .open
        self.reason = reason
        self.authenticator = authenticator
    }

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

    func close() {
        state = required ? .checking : .open
    }

    var showsContent: Bool { state == .open }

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
