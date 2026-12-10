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
    @State private var showSplash = true
    @AppStorage(SettingsKey.appearance) private var appearance = AppAppearance.dark

    init() {
        let store = AppStore()
        _store = State(initialValue: store)
        _link = State(initialValue: MacLink(host: store.activeMac ?? .unset))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                if showSplash {
                    SplashView {
                        withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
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
            .onChange(of: store.snippets) { _, snippets in SavedSnippets.save(snippets) }
        }
    }
}
