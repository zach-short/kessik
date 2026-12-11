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

    init() {
        // Before AppStore reads the Mac list: a fresh install gets the settings of the last one back.
        SettingsBackup.restoreIfNeeded()
        SettingsBackup.start()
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
                RootView()
                if showSplash {
                    SplashView {
                        hasSeenSplash = true
                        withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
                        startOnboarding()
                    }
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(1)
                }
            }
            // Without the splash, the first-run check runs now. With it, the splash runs it when it ends.
            .onAppear { if !showSplash { startOnboarding() } }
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
