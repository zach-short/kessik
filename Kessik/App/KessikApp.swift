import SwiftUI

@main
struct KessikApp: App {
    @State private var store: AppStore
    @State private var link: MacLink
    #if KESSIK_HOME
    @State private var assistant = AssistantLink()
    @State private var desk = DeskStore()
    #endif
    @State private var remote = RemoteLink()
    @State private var connection = ConnectionState()
    @State private var showSplash = !UserDefaults.standard.bool(forKey: SettingsKey.hasSeenSplash)
    @State private var showOnboarding = false
    @AppStorage(SettingsKey.hasSeenSplash) private var hasSeenSplash = false
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @AppStorage(SettingsKey.appearance) private var appearance = AppAppearance.dark
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock: AppLock

    init() {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn {
            UITestMode.prepare()
            _showSplash = State(initialValue: false)
            _lock = State(initialValue: AppLock(isOn: { false }))
            let store = AppStore(hosts: [])
            _store = State(initialValue: store)
            _link = State(initialValue: MacLink(host: .unset))
            AppFont.styleBars()
            return
        }
        #endif
        SettingsBackup.restoreIfNeeded()
        SettingsBackup.start()
        _lock = State(initialValue: AppLock.shared)
        #if KESSIK_HOME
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
                if lock.covered {
                    LockCoverView(lock: lock)
                        .zIndex(2)
                }
            }
            .onAppear { if !showSplash { startOnboarding() } }
            // The lock follows the scene: it locks after more than five minutes away and asks for
            // Face ID when the scene is active again. The cover sits in its own window above sheets;
            // each change of the scene tries that window again, in case no scene was there before.
            .onChange(of: scenePhase, initial: true) { _, phase in
                lock.scenePhaseChanged(phase)
                LockWindow.show(lock.covered, lock: lock)
            }
            .onChange(of: lock.covered, initial: true) { _, covered in LockWindow.show(covered, lock: lock) }
            .onChange(of: onboardingDone, initial: true) { _, done in
                if done { lock.setupFinished(sceneActive: scenePhase == .active) }
            }
            .environment(store)
            .environment(link)
            #if KESSIK_HOME
            .environment(assistant)
            .environment(desk)
            #endif
            .environment(remote)
            .environment(connection)
            .preferredColorScheme(appearance.colorScheme)
            .tint(Theme.accent)
            .font(.appBody)
            .onChange(of: store.snippets) { _, snippets in SavedSnippets.save(snippets) }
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

    private func startOnboarding() {
        let hasMacs = !store.hosts.isEmpty
        if hasMacs { onboardingDone = true }
        showOnboarding = OnboardingGate.shouldShow(done: onboardingDone, hasMacs: hasMacs)
    }
}
