import SwiftUI

// Item 105: where an agent place card goes. The card names an entry of `AgentSurface` by its id;
// `AgentRouter.resolve` turns that id into a target, only for an entry of class `open` that is
// available now. The shell does the move: it closes the drawer and any sheet, switches the tab and
// pushes the page. A `deny` entry, an unknown id or a wrong parameter gives no target, so no card.

/// One place in the app that a card can open. Opening it changes nothing.
enum AgentTarget: Equatable {
    /// A tab of the bar.
    case tab(ShellTab)
    /// A place of the drawer, as the drawer opens it.
    case place(ShellPlace)
    /// A sheet of the shell.
    case sheet(ShellSheet)
    /// The Settings sheet with these pages pushed, and a setup flow over it when one is named.
    case settings([SettingsPage], setup: TabSetup? = nil)
    /// The Guides sheet with one guide open, by the guide's id.
    case guide(String)
    #if KESSIK_HOME
    /// The Chat tab with this page pushed over the chat on screen.
    case chatPage(AssistantRoute)
    /// The Chat tab on a new empty chat.
    case newChat
    /// Open the current draft for typing without sending it.
    case composeChat
    /// The Tasks tab with its archive open.
    case archivedJobs
    /// One job's activity sheet, which holds the link to its terminal. The chat opens it.
    case job(Int)
    #endif
}

enum AgentRouter {
    /// The target of a proposed card, or nil when the phone draws no card for it: an id outside
    /// the registry, an entry that is not available now (Remote while its switch is off), a class
    /// other than `open` (a `deny` entry never routes), or a parameter that is missing, extra or
    /// not a valid value.
    static func resolve(id: String, params: [String: String] = [:],
                        in entries: [AgentSurfaceEntry]) -> AgentTarget? {
        guard let entry = entries.first(where: { $0.id == id }), entry.safety == .open,
              Set(params.keys) == Set(entry.params.keys) else { return nil }
        guard !entry.params.isEmpty else { return entry.target }
        #if KESSIK_HOME
        // The one place with a parameter today: a job, by its id on the mini.
        if entry.params == ["job": .entity("job")], let raw = params["job"], let job = Int(raw), job > 0 {
            return .job(job)
        }
        #endif
        return nil
    }

    /// The same, against the entries available with the Remote switch as it is.
    static func resolve(id: String, params: [String: String] = [:], remote: Bool) -> AgentTarget? {
        resolve(id: id, params: params, in: AgentSurface.entries(remote: remote))
    }
}

extension EnvironmentValues {
    /// Opens an agent target. The shell sets it; a card calls it after the owner's tap.
    @Entry var openAgentTarget: (AgentTarget) -> Void = { _ in }
}
