import Foundation

/// The permission modes a chat may run Claude Code in. Only these two exist here: there is no case
/// for a mode that skips permission checks, so no code path can build one. The raw values are the
/// `--permission-mode` choices of the installed Claude Code (2.1.341 `claude --help`). Every run of
/// either mode also has `--restricted` (no tools that run commands or code), `--setting-sources user`
/// and `--strict-mcp-config`, so the repository's own settings, hooks and MCP servers never load.
enum ClaudeCodeMode: String, Codable, CaseIterable {
    case readOnly = "plan"
    case edits = "acceptEdits"

    var title: String {
        switch self {
        case .readOnly: "Read only"
        case .edits: "Edits files"
        }
    }

    var detail: String {
        switch self {
        case .readOnly:
            "Claude Code can read the files in this folder and talk about them. It cannot change files in this folder or run commands. It may write its plan to its own plans folder on the Mac."
        case .edits:
            "Claude Code can change files in this folder without asking. It cannot run commands. Any other request that needs your permission is refused, and the chat cannot approve it. Changed files can include scripts that run later, when you or your tools run them."
        }
    }
}

enum ClaudeCodeDefaults {
    static let mode: ClaudeCodeMode = .readOnly
}

struct ClaudeCodeChannel: Codable, Equatable {
    var id: String
    var macID: UUID
    var user: String
    var folder: String
    var sessionID: String?
    var mode: ClaudeCodeMode
    var pendingRun: UUID?
    var pendingStarted: Date?
    /// A run whose answer was read. Its folder on the Mac is removed by the next command, so a lost
    /// reply can still be read again until then.
    var readRun: UUID?

    static let mainID = "main"

    init(id: String = ClaudeCodeChannel.mainID, macID: UUID, user: String, folder: String,
         sessionID: String? = nil, mode: ClaudeCodeMode = ClaudeCodeDefaults.mode) {
        self.id = id
        self.macID = macID
        self.user = user
        self.folder = folder
        self.sessionID = sessionID.flatMap(Self.validSession)
        self.mode = mode
    }

    var folderName: String { (folder as NSString).lastPathComponent }

    static func validSession(_ text: String) -> String? {
        UUID(uuidString: text) == nil ? nil : text.lowercased()
    }

    static func validFolder(_ path: String) -> Bool {
        path.hasPrefix("/") && path.count <= 1_024
            && !path.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) }
            && !path.split(separator: "/").contains("..")
    }
}

struct ClaudeCodeStore {
    var defaults: UserDefaults = .standard

    static let defaultsKey = "agent.claudeCode.channels"

    func all() -> [String: ClaudeCodeChannel] {
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let channels = try? JSONDecoder().decode([String: ClaudeCodeChannel].self, from: data) else { return [:] }
        return channels.filter { ClaudeCodeChannel.validFolder($0.value.folder) }
    }

    func channel(_ id: String = ClaudeCodeChannel.mainID) -> ClaudeCodeChannel? {
        all()[id]
    }

    func save(_ channel: ClaudeCodeChannel) {
        var channels = all()
        channels[channel.id] = channel
        write(channels)
    }

    func remove(_ id: String = ClaudeCodeChannel.mainID) {
        var channels = all()
        channels[id] = nil
        write(channels)
    }

    func update(_ id: String, _ change: (inout ClaudeCodeChannel) -> Void) {
        guard var channel = channel(id) else { return }
        change(&channel)
        save(channel)
    }

    private func write(_ channels: [String: ClaudeCodeChannel]) {
        if channels.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else if let data = try? JSONEncoder().encode(channels) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }
}
