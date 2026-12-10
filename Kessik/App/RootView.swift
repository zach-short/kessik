import SwiftUI

/// Which of the two builds this is (design 8.1). One codebase makes both.
///
/// - Kessik: the public app. Chat (the agent chat from item 75), Sessions, Terminal, Remote and
///   Settings. It does not compile the Assistant, jobs or the home agent client (project.yml
///   leaves them out of its sources).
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

    /// The assistant (Chat, Tasks and Work) exists only in Kessik Home. Settings still turns it on.
    var hasAssistant: Bool { self == .home }
}

/// A place that a link inside a page can open, such as "Open Settings" in a guide or "Open
/// Sessions" in Remote. These were the tabs before the floating shell (item 60). The shell maps
/// each one to its new home with `ShellDestination.of(_:remoteOn:)`: Settings is the avatar,
/// Sessions is the round button in Kessik Home and a tab in Kessik, Remote is in the drawer in
/// Kessik Home and a tab in Kessik.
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
        case .assistant: "Chat"
        #endif
        case .settings: "Settings"
        }
    }

    /// The places that their Settings switches turn on, in the order of the old tab bar. Kept
    /// only because AssistantTests and RemoteTests (files outside item 60) still read it; the
    /// shell uses `ShellTab.visible(remote:)` and `ShellPlace.visible(remote:assistant:)`.
    static func visible(assistant: Bool, remote: Bool = false) -> [AppTab] {
        allCases.filter { place in
            switch place {
            #if KESSIK_HOME
            case .assistant: return assistant
            #endif
            case .remote: return remote
            case .sessions, .settings: return true
            }
        }
    }
}

extension EnvironmentValues {
    /// Opens a place, for links such as "Set up in Settings".
    @Entry var showTab: (AppTab) -> Void = { _ in }
}

struct RootView: View {
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.assistantEnabled) private var assistantEnabled = false
    @AppStorage(SettingsKey.remoteEnabled) private var remoteEnabled = false

    /// The floating shell (Shell.swift) holds the tabs, the chrome and the sheets. This view
    /// keeps the liveness checks that feed the one shared connection status.
    var body: some View {
        Shell(assistantEnabled: assistantEnabled, remoteEnabled: remoteEnabled)
        // A socket can die in silence during sleep or a network switch. Check the Sessions link
        // then, and on a timer, so a dead Mac shows a message instead of a hang.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                connectSaved()
                link.checkAlive()
            }
        }
        .onChange(of: NetworkMonitor.shared.changes) { link.checkAlive() }
        // The one shared connection status follows the link and the network, so every page
        // header and the status button read the same answer.
        .onChange(of: link.state) { refreshConnection() }
        // A Mac switch (the Mac menu or Settings) logs in to the new Mac at once.
        .onChange(of: link.host) { connectSaved() }
        .onChange(of: NetworkMonitor.shared.isOnline) { refreshConnection() }
        .onAppear {
            connectSaved()
            refreshConnection()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                // Read live: a captured `scenePhase` keeps the value from when the task started.
                if UIApplication.shared.applicationState == .active { link.checkAlive() }
            }
        }
    }

    /// Logs in to the saved Mac with the saved key or password, once. The Sessions page did this
    /// when it was the first tab; Kessik Home now opens on Chat, so the shell does it for every
    /// tab. `connectSavedOnce` runs only once and only before any login, so the call on the
    /// Sessions page changes nothing.
    private func connectSaved() {
        if link.host.isSet { link.connectSavedOnce() }
    }

    private func refreshConnection() {
        connection.update(link: link.state, phoneOnline: NetworkMonitor.shared.isOnline)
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
