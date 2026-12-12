import SwiftUI

@main
struct KessikApp: App {
    @State private var store: AppStore
    @State private var link: MacLink
    #if KESSIK_HOME
    @State private var assistant = AssistantLink()
    #endif
    @State private var remote = RemoteLink()
    @State private var connection = ConnectionState()
    /// The launch splash plays on a cold install only. See `SplashView`.
    @State private var showSplash = !UserDefaults.standard.bool(forKey: SettingsKey.hasSeenSplash)
    @State private var showOnboarding = false
    @AppStorage(SettingsKey.hasSeenSplash) private var hasSeenSplash = false
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @AppStorage(SettingsKey.appearance) private var appearance = AppAppearance.dark
    @Environment(\.scenePhase) private var scenePhase
    /// The app lock (item 132). Made in `init`, after the migration, so it reads the migrated switch.
    @State private var lock: AppLock

    init() {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn {
            UITestMode.prepare()
            _showSplash = State(initialValue: false)
            _lock = State(initialValue: AppLock(isOn: { false }))
            // Kept in memory with no Mac, so nothing connects.
            let store = AppStore(hosts: [])
            _store = State(initialValue: store)
            _link = State(initialValue: MacLink(host: .unset))
            AppFont.styleBars()
            return
        }
        #endif
        // Before AppStore reads the Mac list: a fresh install gets the settings of the last one back.
        SettingsBackup.restoreIfNeeded()
        SettingsBackup.start()
        // Item 132: the lock is on for every install, once, also where the old Face ID switch was off.
        AppLock.migrate()
        _lock = State(initialValue: AppLock.shared)
        #if KESSIK_HOME
        // Item 102: the old tap approval key is retired. Its Keychain item goes, once.
        ApprovalKey.retireTapKey()
        #endif
        let store = AppStore()
        _store = State(initialValue: store)
        _link = State(initialValue: MacLink(host: store.activeMac ?? .unset))
        AppFont.styleBars()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Until the first unlock of this launch the app shows no content, so nothing logs
                // in or asks for a key behind the cover.
                if lock.hasUnlocked {
                    RootView()
                } else {
                    Theme.background.ignoresSafeArea()
                }
                if showSplash {
                    SplashView {
                        hasSeenSplash = true
                        withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
                        startOnboarding()
                    }
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(1)
                }
                // The cover in this window too, for the moment before the cover window has a scene.
                if lock.covered {
                    LockCoverView(lock: lock)
                        .zIndex(2)
                }
            }
            // Without the splash, the first-run check runs now. With it, the splash runs it when it ends.
            .onAppear { if !showSplash { startOnboarding() } }
            // The lock follows the scene: it locks after more than five minutes away and asks for
            // Face ID when the scene is active again. The cover sits in its own window above sheets;
            // each change of the scene tries that window again, in case no scene was there before.
            .onChange(of: scenePhase, initial: true) { _, phase in
                lock.scenePhaseChanged(phase)
                LockWindow.show(lock.covered, lock: lock)
            }
            .onChange(of: lock.covered, initial: true) { _, covered in LockWindow.show(covered, lock: lock) }
            // A new install asks for Face ID first when the first-run flow ends, not in front of it.
            .onChange(of: onboardingDone, initial: true) { _, done in
                if done { lock.setupFinished(sceneActive: scenePhase == .active) }
            }
            .environment(store)
            .environment(link)
            #if KESSIK_HOME
            .environment(assistant)
            #endif
            .environment(remote)
            .environment(connection)
            .preferredColorScheme(appearance.colorScheme)
            .tint(Theme.accent)
            .font(.appBody)
            .onChange(of: store.snippets) { _, snippets in SavedSnippets.save(snippets) }
            // First run (design 7): four steps, Close on each. It ends on the start tab of the
            // shell (`ShellTab.start`): Sessions in Kessik, Chat in Kessik Home.
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingFlow {
                    onboardingDone = true
                    showOnboarding = false
                }
                .environment(store)
                .environment(link)
                .preferredColorScheme(appearance.colorScheme)
                .tint(Theme.accent)
                .font(.appBody)
            }
        }
    }

    /// Shows the first-run flow once, on a phone with no Mac saved. A phone that already has a Mac,
    /// such as one updated from an older build, is marked done and never sees it.
    private func startOnboarding() {
        let hasMacs = !store.hosts.isEmpty
        if hasMacs { onboardingDone = true }
        showOnboarding = OnboardingGate.shouldShow(done: onboardingDone, hasMacs: hasMacs)
    }
}
