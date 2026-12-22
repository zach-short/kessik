import SwiftUI

enum AgentTarget: Equatable {
    case tab(ShellTab)
    case place(ShellPlace)
    case sheet(ShellSheet)
    case settings([SettingsPage], setup: TabSetup? = nil)
    case guide(String)
    #if KESSIK_HOME
    case chatPage(AssistantRoute)
    case newChat
    case composeChat
    case archivedJobs
    case job(Int)
    #endif
}

enum AgentRouter {
    static func resolve(id: String, params: [String: String] = [:],
                        in entries: [AgentSurfaceEntry]) -> AgentTarget? {
        guard let entry = entries.first(where: { $0.id == id }), entry.safety == .open,
              Set(params.keys) == Set(entry.params.keys) else { return nil }
        guard !entry.params.isEmpty else { return entry.target }
        #if KESSIK_HOME
        if entry.params == ["job": .entity("job")], let raw = params["job"], let job = Int(raw), job > 0 {
            return .job(job)
        }
        #endif
        return nil
    }

    static func resolve(id: String, params: [String: String] = [:], remote: Bool) -> AgentTarget? {
        resolve(id: id, params: params, in: AgentSurface.entries(remote: remote))
    }
}

extension EnvironmentValues {
    @Entry var openAgentTarget: (AgentTarget) -> Void = { _ in }
}
