import SwiftUI

enum Edition: String {
    case kessik, home

    static var current: Edition {
        #if KESSIK_HOME
        .home
        #else
        .kessik
        #endif
    }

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
        case .assistant: "Chat"
        #endif
        case .settings: "Settings"
        }
    }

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
    @Entry var showTab: (AppTab) -> Void = { _ in }
}

struct RootView: View {
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.assistantEnabled) private var assistantEnabled = false
    @AppStorage(SettingsKey.remoteEnabled) private var remoteEnabled = false

    var body: some View {
        Shell(assistantEnabled: assistantEnabled, remoteEnabled: remoteEnabled)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                connectSaved()
                link.checkAlive()
            }
        }
        .onChange(of: NetworkMonitor.shared.changes) { link.checkAlive() }
        .onChange(of: link.state) { refreshConnection() }
        .onChange(of: link.host) { connectSaved() }
        .onChange(of: NetworkMonitor.shared.isOnline) { refreshConnection() }
        .onAppear {
            connectSaved()
            refreshConnection()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if UIApplication.shared.applicationState == .active { link.checkAlive() }
            }
        }
    }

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
