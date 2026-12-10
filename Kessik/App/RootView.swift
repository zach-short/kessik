import SwiftUI

/// Which of the two builds this is (design 8.1). One codebase makes both.
///
/// - Kessik: the public app. Sessions, Terminal, Remote and Settings. It does not compile the
///   Assistant, jobs or the home agent client (project.yml leaves them out of its sources).
/// - Kessik Home: the owner's personal app. Everything in Kessik plus the Assistant, compiled only when the
///   build sets `KESSIK_HOME` (Config/Home.xcconfig). It is never uploaded to the App Store.
enum Edition: String {
    case kessik, home

    static var current: Edition {
        #if KESSIK_HOME
        .home
        #else
        .kessik
        #endif
    }

    /// The Assistant tab exists only in Kessik Home. Inside it, Settings still turns it on.
    var hasAssistant: Bool { self == .home }
}

enum AppTab: String, CaseIterable, Identifiable {
    #if KESSIK_HOME
    case sessions, remote, assistant, settings
    #else
    case sessions, remote, settings
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sessions: "Sessions"
        case .remote: "Remote"
        #if KESSIK_HOME
        case .assistant: "Assistant"
        #endif
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .sessions: "terminal"
        case .remote: "av.remote"
        #if KESSIK_HOME
        case .assistant: "bubble.left.and.text.bubble.right"
        #endif
        case .settings: "gearshape"
        }
    }

    /// The tabs to show. The Assistant tab needs the home assistant on the Mac and the Remote tab
    /// needs Kessik Remote on the Mac, so Settings turns each one on. The public edition has no
    /// Assistant tab, so `assistant` changes nothing there.
    static func visible(assistant: Bool, remote: Bool = false) -> [AppTab] {
        allCases.filter { tab in
            #if KESSIK_HOME
            if tab == .assistant { return assistant }
            #endif
            return tab != .remote || remote
        }
    }
}

extension EnvironmentValues {
    /// Switches the tab, for links such as "Set up in Settings".
    @Entry var showTab: (AppTab) -> Void = { _ in }
}

struct RootView: View {
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .sessions
    @AppStorage(SettingsKey.assistantEnabled) private var assistantEnabled = false
    @AppStorage(SettingsKey.remoteEnabled) private var remoteEnabled = false

    private var tabs: [AppTab] { AppTab.visible(assistant: assistantEnabled, remote: remoteEnabled) }

    /// The system tab bar. It floats on iOS 26, gives every stack the right bottom inset, stays
    /// under the keyboard and follows Dynamic Type, so no screen has to make room for it by hand.
    /// A screen that owns the bottom edge, such as a chat, hides it with
    /// `.toolbar(.hidden, for: .tabBar)`.
    var body: some View {
        TabView(selection: $tab) {
            ForEach(tabs) { item in
                page(item)
                    .tabItem { Label(item.title, systemImage: item.symbol) }
                    .tag(item)
            }
        }
        .environment(\.showTab) { tab = $0 }
        .sensoryFeedback(.selection, trigger: tab)
        // Turning the Assistant or Remote off while on its tab moves to Settings, where the switch is.
        #if KESSIK_HOME
        .onChange(of: assistantEnabled) { _, on in
            if !on, tab == .assistant { tab = .settings }
        }
        #endif
        .onChange(of: remoteEnabled) { _, on in
            if !on, tab == .remote { tab = .settings }
        }
        // A socket can die in silence during sleep or a network switch. Check the Sessions link
        // then, and on a timer, so a dead Mac shows a message instead of a hang.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { link.checkAlive() }
        }
        .onChange(of: NetworkMonitor.shared.changes) { link.checkAlive() }
        // The one shared connection status follows the link and the network, so every page
        // header reads the same answer.
        .onChange(of: link.state) { refreshConnection() }
        .onChange(of: NetworkMonitor.shared.isOnline) { refreshConnection() }
        .onAppear { refreshConnection() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                // Read live: a captured `scenePhase` keeps the value from when the task started.
                if UIApplication.shared.applicationState == .active { link.checkAlive() }
            }
        }
    }

    private func refreshConnection() {
        connection.update(link: link.state, phoneOnline: NetworkMonitor.shared.isOnline)
    }

    @ViewBuilder
    private func page(_ item: AppTab) -> some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            switch item {
            case .sessions: SessionsView()
            case .remote: RemoteView()
            #if KESSIK_HOME
            case .assistant: AssistantView()
            #endif
            case .settings: SettingsView()
            }
        }
    }
}

#Preview {
    RootView()
        .environment(AppStore.preview)
        .environment(MacLink(host: AppStore.preview.hosts[0]))
        #if KESSIK_HOME
        .environment(AssistantLink())
        #endif
        .environment(RemoteLink())
        .environment(ConnectionState())
        .preferredColorScheme(.dark)
}

#if !KESSIK_HOME
/// Settings names `AssistantSection` on its Tabs page. The public edition does not compile the
/// Assistant, so this empty page stands in for it there until Settings hides that row behind
/// `KESSIK_HOME` (Settings is not this file's to change).
struct AssistantSection: View {
    var body: some View { EmptyView() }
}
#endif
