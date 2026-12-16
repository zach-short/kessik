import CryptoKit
import Foundation

// Item 105 (design: docs/design/agent-places-and-settings-2026-12-10.md, section 2.1). The app
// describes itself once, where each part is defined. Every tab, drawer place, sheet, Chat page,
// Settings page, guide and setup flow gives an entry, or names the entry that covers it, in an
// exhaustive switch: a new case does not compile without one. The phone sends the list to the
// mini (`surface-set`); the model proposes a card by id; the phone draws the card from this list,
// never from model text, and the owner taps it.

/// What one tap on an entry's card may do (design 2.2).
enum AgentSurfaceClass: String, CaseIterable {
    /// Opens a place. Changes nothing.
    case open
    /// Sets one phone setting, with Undo (item 106).
    case change
    /// Runs one reversible verb on the mini (item 107).
    case act
    /// Never one tap: opens the signed approval flow.
    case signed
    /// Nothing. The owner changes it in Settings. The phone never draws an action for it.
    case deny
}

enum AgentSurfaceKind: String {
    case place, setting, action
}

/// The values a parameter may take, as the mini checks them.
enum AgentSurfaceParam: Equatable {
    case values([String])
    /// The id of one of the mini's own rows: `job` or `chat`.
    case entity(String)
    case range(Int, Int)

    var wire: [String: Any] {
        switch self {
        case .values(let values): ["values": values]
        case .entity(let name): ["entity": name]
        case .range(let low, let high): ["min": low, "max": high]
        }
    }
}

/// One thing the agent may name. The title, summary, path and symbol are fixed app strings.
struct AgentSurfaceEntry: Equatable, Identifiable {
    /// Stable, dotted, lower case: `settings.appearance`.
    var id: String
    var kind: AgentSurfaceKind
    var title: String
    /// One line for the model: what the place is, with the words a person may use for it.
    var summary: String
    var safety: AgentSurfaceClass
    /// The SF Symbol the card shows.
    var symbol: String
    /// Where the place is, as the card shows it: "Settings > Appearance".
    var path: String
    var params: [String: AgentSurfaceParam] = [:]
    /// True for a place that shows only while the Remote switch is on.
    var needsRemote = false
    /// Where the card goes. Nil for a `deny` entry, which never routes.
    var target: AgentTarget?

    static func place(_ id: String, _ title: String, _ summary: String, symbol: String, path: String,
                      target: AgentTarget, needsRemote: Bool = false) -> AgentSurfaceEntry {
        AgentSurfaceEntry(id: id, kind: .place, title: title, summary: summary, safety: .open, symbol: symbol,
                          path: path, needsRemote: needsRemote, target: target)
    }

    static func denied(_ id: String, _ title: String, _ summary: String) -> AgentSurfaceEntry {
        AgentSurfaceEntry(id: id, kind: .setting, title: title, summary: summary, safety: .deny, symbol: "lock",
                          path: "", target: nil)
    }
}

/// What one case of a source type gives the registry: its own entry, or the id of the entry that
/// already covers it (a sheet that is also a drawer place). The test checks that the id exists.
enum AgentSurfaceSource {
    case entry(AgentSurfaceEntry)
    case covered(by: String)

    var ownEntry: AgentSurfaceEntry? {
        if case .entry(let entry) = self { entry } else { nil }
    }
}

enum AgentSurface {
    /// Every case of every source type, named for the test's messages.
    static var sources: [(name: String, source: AgentSurfaceSource)] {
        var out: [(String, AgentSurfaceSource)] = []
        out += ShellTab.allCases.map { ("ShellTab.\($0.rawValue)", $0.agentSource) }
        out += ShellPlace.allCases.map { ("ShellPlace.\($0.rawValue)", $0.agentSource) }
        out += ShellSheet.allCases.map { ("ShellSheet.\($0.rawValue)", $0.agentSource) }
        #if KESSIK_HOME
        out += AssistantRoute.Page.allCases.map { ("AssistantRoute.\($0.rawValue)", $0.agentSource) }
        out += AgentInnerPlace.allCases.map { ("AgentInnerPlace.\($0.rawValue)", $0.agentSource) }
        out += AppSetting.allCases.map { ("AppSetting.\($0.rawValue)", .entry($0.entry)) }
        #endif
        out += SettingsPage.allCases.map { ("SettingsPage.\($0.rawValue)", $0.agentSource) }
        out += TabSetup.allCases.map { ("TabSetup.\($0.rawValue)", $0.agentSource) }
        out += Guide.all.map { ("Guide.\($0.id)", .entry(guideEntry($0))) }
        out += AgentDenied.allCases.map { ("AgentDenied.\($0.rawValue)", .entry($0.entry)) }
        return out
    }

    /// Every entry, in a fixed order.
    static var all: [AgentSurfaceEntry] { sources.compactMap(\.source.ownEntry) }

    /// The entries available now: Remote only while its switch is on.
    static func entries(remote: Bool) -> [AgentSurfaceEntry] {
        all.filter { !$0.needsRemote || remote }
    }

    static func entry(_ id: String) -> AgentSurfaceEntry? { all.first { $0.id == id } }

    /// The classes this build draws a card for, so the only ones the mini hears about. A class
    /// joins the manifest with the row that draws its card: `change` with item 106, `act` and
    /// `signed` with item 107. Until then the model cannot propose them.
    static let published: Set<AgentSurfaceClass> = [.open, .change, .deny]

    private static func guideEntry(_ guide: Guide) -> AgentSurfaceEntry {
        .place("guide.\(guide.id)", guide.title, plain(guide.summary), symbol: guide.symbol,
               path: "Guides > \(guide.title)", target: .guide(guide.id))
    }

    // MARK: Manifest

    /// What `surface-set` sends: the entries of the published classes, available now, and a hash
    /// of them. The mini stores the newest one; `ping` returns the hash it holds.
    struct Manifest {
        var hash: String
        var entries: [[String: Any]]

        var payload: [String: Any] { ["hash": hash, "entries": entries] }
    }

    static func manifest(remote: Bool) -> Manifest {
        let rows: [[String: Any]] = entries(remote: remote)
            .filter { published.contains($0.safety) }
            .map(wire)
        let data = (try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])) ?? Data()
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return Manifest(hash: hash, entries: rows)
    }

    static func wire(_ entry: AgentSurfaceEntry) -> [String: Any] {
        var row: [String: Any] = ["id": entry.id, "kind": entry.kind.rawValue, "title": entry.title,
                                  "class": entry.safety.rawValue, "summary": entry.summary]
        if !entry.params.isEmpty { row["params"] = entry.params.mapValues(\.wire) }
        return row
    }

    // MARK: Text rules (the mini's own, store.py)

    static let titleLimit = 60
    static let summaryLimit = 200
    /// The characters the mini takes in a title or a summary.
    static let plainCharacters = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 .,'\u{2019}()&/:;?!+>-")

    /// A fixed app text as the mini takes it: characters outside the plain set become spaces,
    /// spaces fold, and the text is cut to the summary limit.
    static func plain(_ text: String) -> String {
        let mapped = String(text.unicodeScalars.map { plainCharacters.contains($0) ? Character($0) : " " })
        let folded = mapped.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return String(folded.prefix(summaryLimit)).trimmingCharacters(in: .whitespaces)
    }

    static func isPlain(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy(plainCharacters.contains) && !text.contains("\n")
    }

    static func isValidID(_ id: String) -> Bool {
        id.count <= 64 && id.range(of: #"^[a-z0-9]+([.-][a-z0-9]+)*$"#, options: .regularExpression) != nil
    }
}

// MARK: - Sources

#if KESSIK_HOME
/// Places inside a page that no enum of the shell names.
enum AgentInnerPlace: String, CaseIterable {
    case newChat, archivedJobs, jobTerminal

    var agentSource: AgentSurfaceSource {
        switch self {
        case .newChat:
            .entry(.place("chat.new", "New chat", "Starts a new empty chat",
                          symbol: "square.and.pencil", path: "Menu > New chat", target: .newChat))
        case .archivedJobs:
            .entry(.place("jobs.archived", "Archived tasks", "Restore archived tasks",
                          symbol: "archivebox", path: "Tasks > Archived tasks", target: .archivedJobs))
        case .jobTerminal:
            .entry(AgentSurfaceEntry(id: "job.terminal", kind: .place, title: "A job's terminal",
                                     summary: "Opens one job's activity, with the link to its terminal. It never types",
                                     safety: .open, symbol: "apple.terminal", path: "Tasks > Activity > Terminal",
                                     params: ["job": .entity("job")], target: nil))
        }
    }
}
#endif

/// The deny list (design 4.4): in the registry so the model can say "that is yours to change, in
/// Settings", and never actionable. The mini refuses a card for any of them, and the phone has no
/// target for them.
enum AgentDenied: String, CaseIterable {
    case faceID, sshKey, passwords, macsEdit, macsActive, macsJumpHost, sessionType, notificationsPermission
    #if KESSIK_HOME
    case assistantUser, assistantTab, capabilitiesToggle, approvalLevel, approvalKey, approvalPin, breaker
    case privacyTaint, privacySenderNotes, jobApprove, jobStart, draftSend, chatPurge, factDelete, factAdd
    case bridgeStart
    #endif

    var entry: AgentSurfaceEntry {
        switch self {
        case .faceID: .denied("security.face-id", "Require Face ID", "Login security. Yours to change in Settings > Security")
        case .sshKey: .denied("security.ssh-key", "Device SSH key", "Make, replace or delete the login key. Yours, in Settings > Security")
        case .passwords: .denied("security.passwords", "Saved passwords", "Save or forget passwords. Yours, in Settings > Security")
        case .macsEdit: .denied("macs.edit", "Add, edit or remove a Mac", "Changes where keys and commands go. Yours, in Settings > Macs")
        case .macsActive: .denied("macs.active", "Switch the active Mac", "Changes where commands go. Yours, in Settings > Macs")
        case .macsJumpHost: .denied("macs.jump-host", "Jump hosts", "Changes the route to a Mac. Yours, in Settings > Macs")
        case .sessionType: .denied("session.type", "Type into a terminal", "The agent never types into a session or answers its prompt")
        case .notificationsPermission: .denied("notifications.permission", "Notification permission", "A system setting, in the phone's Settings app")
        #if KESSIK_HOME
        case .assistantUser: .denied("assistant.user", "Assistant Mac user", "Changes which account the assistant key reaches. Yours, in Settings > Tabs")
        case .assistantTab: .denied("assistant.tab", "Turn the assistant off", "Yours, in Settings > Tabs > Assistant")
        case .capabilitiesToggle: .denied("capabilities.toggle", "Assistant parts on or off", "Permissions. Yours, in What the assistant can do")
        case .approvalLevel: .denied("approval.level", "Approval levels", "Approvals. Yours to change")
        case .approvalKey: .denied("approval.key", "Approval keys", "Approvals. Yours to change")
        case .approvalPin: .denied("approval.pin", "Approval pins and Face ID", "Approvals. Yours to change")
        case .breaker: .denied("breaker", "The breaker", "The safety stop. Yours to change")
        case .privacyTaint: .denied("privacy.taint", "Taint and privacy rules", "Privacy. Yours to change")
        case .privacySenderNotes: .denied("privacy.sender-notes", "Sender notes", "Privacy. Yours to change in Shadow drafts")
        case .jobApprove: .denied("job.approve", "Approve or reject a job", "Only your signed tap on the job card approves")
        case .jobStart: .denied("job.start", "Start a job", "A job starts only after your signed approval")
        case .draftSend: .denied("draft.send", "Send mail", "The agent never sends mail or a message")
        case .chatPurge: .denied("chat.purge", "Purge a chat", "A delete with no undo. Yours, in Recently deleted")
        case .factDelete: .denied("fact.delete", "Delete a fact", "Yours, in About me")
        case .factAdd: .denied("fact.add", "Add a fact", "Yours, in About me, or tell the assistant to remember")
        case .bridgeStart: .denied("job.start-through-bridge", "Start jobs through the bridge", "How every job starts. Yours, in Settings > Tabs > Assistant")
        #endif
        }
    }
}
