import Foundation

// The mapping from a chat channel to a Claude Code session on one of the user's Macs (item 76,
// answer 6 way (a)). A channel maps to one saved Mac, one repository folder on it, one Claude Code
// session id and one permission mode. The mapping lives on the phone, in app settings. Kessik never
// writes to the repository to keep it.

/// The permission modes a chat may run Claude Code in. Only these two exist here: there is no case
/// for a mode that skips permission checks, so no code path can build one. The raw values are the
/// `--permission-mode` choices of the installed Claude Code (2.1.341 `claude --help`). Every run of
/// either mode also has `--restricted` (no tools that run commands or code), `--setting-sources user`
/// and `--strict-mcp-config`, so the repository's own settings, hooks and MCP servers never load.
enum ClaudeCodeMode: String, Codable, CaseIterable {
    /// Plan mode: Claude Code reads the folder and talks about it. It cannot change files in the folder
    /// or run commands. It may write its plan to Claude Code's own plans folder.
    case readOnly = "plan"
    /// Edits in the folder are accepted without a prompt. It cannot run commands. Anything else that
    /// would prompt is refused, because the chat runs with `--permission-prompts none` and has no
    /// approve button.
    case edits = "acceptEdits"

    /// The mode in plain words, for the settings.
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

/// The default permission mode of a chat channel.
///
/// WAITS FOR THE OWNER'S CALL (item 76, "Ask before building"). Until the owner answers, the default is
/// the read only mode, so a chat can read the repository and talk about it but cannot edit or run
/// commands. Change the default here only, and only after the owner's call is answered. A user turns
/// on editing for one channel in that channel's settings, after a plain confirmation.
enum ClaudeCodeDefaults {
    static let mode: ClaudeCodeMode = .readOnly
}

/// One channel's Claude Code session.
struct ClaudeCodeChannel: Codable, Equatable {
    /// The channel this chat belongs to. The public edition has one chat today, `mainID`.
    var id: String
    /// The saved Mac that Claude Code runs on.
    var macID: UUID
    /// The login user on that Mac when the channel was set up.
    var user: String
    /// The repository folder on the Mac, as an absolute path.
    var folder: String
    /// The Claude Code session id to resume, from the first answer. Nil starts a new session.
    var sessionID: String?
    /// The permission mode of this channel.
    var mode: ClaudeCodeMode
    /// The run on the Mac whose answer has not been read yet, and when it started. Kept here, not
    /// only in the adapter, so a run goes on being followed after the chat comes back or reconnects,
    /// and a second run on the same session never starts while it works.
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

    /// The folder's last part, for titles.
    var folderName: String { (folder as NSString).lastPathComponent }

    /// A session id is used only when it is a UUID. Anything else is dropped, so no other text can
    /// reach the command line through it.
    static func validSession(_ text: String) -> String? {
        UUID(uuidString: text) == nil ? nil : text.lowercased()
    }

    /// A folder is used only when it is an absolute path on one line, with no `..` part.
    static func validFolder(_ path: String) -> Bool {
        path.hasPrefix("/") && path.count <= 1_024
            && !path.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) }
            && !path.split(separator: "/").contains("..")
    }
}

/// The saved channels, in app settings, by channel id.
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

    /// Changes one saved channel in place, when it is still saved.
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
