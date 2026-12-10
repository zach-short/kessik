import Foundation

// What each tmux session on a Mac is doing, for the Sessions sheet (design 5.6 of
// docs/design/duet-gap-2026-12-10.md). The state comes, in order, from agent-status files on the
// Mac, then from the screen of the session's pane. Jobs from the bridge add a title and the
// "Ready for review" badge later; nothing here reads the bridge, so this compiles in the public
// edition. Everything read from a Mac is hostile text.

/// The groups of the Sessions sheet.
enum SessionState: String, Hashable, CaseIterable {
    /// A Claude Code menu or question waits for a person. agent-status "waiting".
    case needsInput
    /// Claude is at work. agent-status "busy".
    case working
    /// Claude stopped and the next move is the person's. agent-status "done".
    case yourTurn
    /// A tmux session that is not Claude.
    case shell
    case unknown
}

/// Where a session's state came from.
enum SessionStateSource: String, Hashable {
    case agentStatus
    case pane
    case none
}

struct SessionStatus: Hashable {
    var state: SessionState
    var source: SessionStateSource
    /// When agent-status last wrote the state. Nil for the pane fallback.
    var changed: Date?
    /// Set by item 62 from the bridge's jobs: the job's title, and whether it ended with a
    /// passing gate and commits. Always empty here.
    var jobTitle: String?
    var readyForReview = false

    init(state: SessionState, source: SessionStateSource, changed: Date? = nil) {
        self.state = state
        self.source = source
        self.changed = changed
    }

    static let unknown = SessionStatus(state: .unknown, source: .none)
}

// MARK: One agent-status file

/// One `~/.cache/agent-status/<session id>.json`. Only `state`, `pids`, `time` and `cwd` are read;
/// other keys are ignored. `cwd` is kept for display and job matching, never used as a path.
struct AgentStatus: Equatable {
    /// A real file is a few hundred bytes.
    static let sizeCap = 16 * 1024
    static let maxPids = 16
    static let maxCwd = 1024

    var state: SessionState
    var pids: [Int]
    var changed: Date?
    var cwd: String?

    enum Problem: Error, Equatable {
        case missing
        case link
        case notAFile
        case tooLarge
        case notJSON
        /// The state word is missing or is not busy, waiting or done.
        case badState
    }

    /// busy, waiting and done, and no other word.
    static func state(for word: String) -> SessionState? {
        switch word {
        case "busy": .working
        case "waiting": .needsInput
        case "done": .yourTurn
        default: nil
        }
    }

    static func parse(_ data: Data) -> Result<AgentStatus, Problem> {
        guard data.count <= sizeCap else { return .failure(.tooLarge) }
        guard let object = try? JSONSerialization.jsonObject(with: data), let json = object as? [String: Any] else {
            return .failure(.notJSON)
        }
        guard let word = json["state"] as? String, let state = state(for: word) else {
            return .failure(.badState)
        }
        // A wrong type on any other key drops that key, not the file.
        let pids = ((json["pids"] as? [Any]) ?? []).prefix(maxPids).compactMap { value -> Int? in
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let pid = number.intValue
            return pid > 1 && Double(pid) == number.doubleValue ? pid : nil
        }
        var changed: Date?
        if let number = json["time"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
           number.doubleValue > 0, number.doubleValue < 1e11 {
            changed = Date(timeIntervalSince1970: number.doubleValue)
        }
        var cwd = json["cwd"] as? String
        if let value = cwd, value.utf8.count > maxCwd || value.contains(where: \.isNewline) { cwd = nil }
        return .success(AgentStatus(state: state, pids: pids, changed: changed, cwd: cwd))
    }

    /// Reads one file the way the Mac's command does: a link is refused, not followed, anything
    /// but a plain file is refused, and at most `sizeCap` bytes are accepted.
    static func read(at url: URL) -> Result<AgentStatus, Problem> {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else {
            switch errno {
            case ENOENT: return .failure(.missing)
            case ELOOP: return .failure(.link)
            default: return .failure(.notAFile)
            }
        }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return .failure(.notAFile) }
        guard Int(info.st_size) <= sizeCap else { return .failure(.tooLarge) }
        var buffer = [UInt8](repeating: 0, count: sizeCap + 1)
        var count = 0
        while count < buffer.count {
            let n = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress! + count, $0.count - count) }
            guard n > 0 else { break }
            count += n
        }
        return parse(Data(buffer[..<count]))
    }

    /// A Claude session id as a file name: letters, digits, `-` and `_`, at most 128.
    static func isSessionID<S: StringProtocol>(_ text: S) -> Bool {
        !text.isEmpty && text.utf8.count <= 128
            && text.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_") }
    }
}

// MARK: The sessions of one Mac

/// The sessions of one saved Mac. A Mac that does not answer has no sessions and a short reason,
/// never an error. The name is the short name the person gave the Mac, never a host or an address.
struct MacSessions: Identifiable {
    enum Outcome {
        case sessions([TmuxSession])
        case noTmux
        /// A fixed reason, never the error's own text, which can hold the address.
        case notReachable(String)
    }

    var id: UUID
    var macName: String
    var outcome: Outcome

    static let didNotAnswer = "did not answer"
}

enum SessionStateReader {
    /// What the first command found, before the join.
    struct Snapshot {
        struct Pane: Equatable {
            var session: String
            var pid: Int
            var active: Bool
            var command: String
        }

        var home: String?
        var noTmux = false
        var sessions: [TmuxSession] = []
        var panes: [Pane] = []
        /// Pane pid to Claude session id, from ~/.claude/sessions/<pid>.json.
        var claudeIDs: [Int: String] = [:]
        /// Nil when the Mac has no agent-status folder. Files that fail the checks are left out.
        var statusFiles: [String: AgentStatus]?
    }

    static let maxLines = 2000
    /// The pane command caps the screen at 32 KB; this is that and its base64 growth.
    static let screenCap = 32 * 1024

    /// Reads one Mac: the state command, then the pane command only when there is no agent-status
    /// folder. `run` sends one command over SSH. A failure gives `notReachable`, never a throw.
    static func read(mac: Host, run: (String) async throws -> String) async -> MacSessions {
        let result = MacSessions(id: mac.id, macName: mac.name, outcome: .notReachable(MacSessions.didNotAnswer))
        guard let output = try? await run(Tmux.sessionStateCommand) else { return result }
        let snapshot = parse(output)
        if snapshot.noTmux { return MacSessions(id: mac.id, macName: mac.name, outcome: .noTmux) }
        var screens: [Int: [String]]?
        if snapshot.statusFiles == nil, !snapshot.sessions.isEmpty {
            screens = (try? await run(Tmux.paneScreenCommand)).map(parseScreens)
        }
        return MacSessions(id: mac.id, macName: mac.name, outcome: .sessions(join(snapshot, screens: screens)))
    }

    static func parse(_ output: String) -> Snapshot {
        var snapshot = Snapshot()
        var lines = output.split(separator: "\n", omittingEmptySubsequences: false).prefix(maxLines)
        guard let first = lines.first else { return snapshot }
        lines = lines.dropFirst()
        snapshot.home = String(first)
        var files: [String: AgentStatus] = [:]
        var sawFolder = false
        for line in lines {
            if line == Tmux.noTmuxMarker { snapshot.noTmux = true; return snapshot }
            if line == Tmux.agentStatusMarker { sawFolder = true; continue }
            guard line.count > 2, line.dropFirst().first == " " else { continue }
            let body = line.dropFirst(2)
            switch line.first {
            case "L":
                if let session = Tmux.session(fromListLine: body, home: snapshot.home) {
                    snapshot.sessions.append(session)
                }
            case "P":
                let f = body.split(separator: ":", maxSplits: 3, omittingEmptySubsequences: false)
                guard f.count == 4, f[0].count == 2, let pid = Int(f[1]), pid > 1 else { continue }
                snapshot.panes.append(.init(session: String(f[2]), pid: pid, active: f[0] == "11", command: String(f[3])))
            case "C":
                let f = body.split(separator: " ")
                guard f.count == 2, let pid = Int(f[0]), pid > 1, AgentStatus.isSessionID(f[1]) else { continue }
                snapshot.claudeIDs[pid] = String(f[1])
            case "F":
                let f = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
                guard f.count == 2, AgentStatus.isSessionID(f[0]), f[1].utf8.count <= (AgentStatus.sizeCap + 1) * 4 / 3 + 4,
                      let data = Data(base64Encoded: String(f[1])),
                      case .success(let status) = AgentStatus.parse(data) else { continue }
                files[String(f[0])] = status
            default:
                continue
            }
        }
        if sawFolder { snapshot.statusFiles = files }
        snapshot.sessions.sort { $0.created > $1.created }
        return snapshot
    }

    /// `K <pane pid> <base64>` lines to the screen lines of each pane.
    static func parseScreens(_ output: String) -> [Int: [String]] {
        var screens: [Int: [String]] = [:]
        for line in output.split(separator: "\n").prefix(maxLines) {
            let f = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: false)
            guard f.count >= 2, f[0] == "K", let pid = Int(f[1]), pid > 1 else { continue }
            let encoded = f.count == 3 ? f[2] : ""
            guard encoded.utf8.count <= screenCap * 4 / 3 + 4, let data = Data(base64Encoded: String(encoded)) else { continue }
            screens[pid] = screenLines(data)
        }
        return screens
    }

    /// The screen as lines, without the blank rows under the last text. A screen cut at the cap
    /// starts mid line, so that first line goes.
    static func screenLines(_ data: Data) -> [String] {
        var lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
        if data.count >= screenCap, !lines.isEmpty { lines.removeFirst() }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        return lines
    }

    /// Gives each session its state. `screens` is nil when the pane command did not run or failed.
    static func join(_ snapshot: Snapshot, screens: [Int: [String]]?) -> [TmuxSession] {
        snapshot.sessions.map { session in
            var session = session
            let panes = snapshot.panes.filter { $0.session == session.name }.sorted { $0.active && !$1.active }
            session.status = status(of: panes, snapshot: snapshot, screens: screens)
            return session
        }
    }

    /// The state that most needs a person wins when a session has more than one Claude pane.
    private static let priority: [SessionState] = [.needsInput, .working, .yourTurn]

    private static func status(of panes: [Snapshot.Pane], snapshot: Snapshot, screens: [Int: [String]]?) -> SessionStatus {
        let claude = panes.contains { snapshot.claudeIDs[$0.pid] != nil || looksLikeClaude($0.command) }
        if let files = snapshot.statusFiles {
            let found = panes.compactMap { pane -> AgentStatus? in
                // Both ways need the pane's foreground process to be Claude, so a shell left in an
                // old file's parent list, or a new shell that reuses an old pid, takes no state.
                guard looksLikeClaude(pane.command) else { return nil }
                if let id = snapshot.claudeIDs[pane.pid], let file = files[id] { return file }
                // Claude under a shell: the pane pid is a parent, and agent-status lists the parents.
                return files.values.filter { $0.pids.contains(pane.pid) }
                    .max { ($0.changed ?? .distantPast) < ($1.changed ?? .distantPast) }
            }
            if let best = found.min(by: { rank($0.state) < rank($1.state) }) {
                return SessionStatus(state: best.state, source: .agentStatus, changed: best.changed)
            }
            return claude ? .unknown : SessionStatus(state: .shell, source: .none)
        }
        // The fallback: the active pane's screen.
        guard let pane = panes.first, let screen = screens?[pane.pid] else {
            return claude ? .unknown : SessionStatus(state: .shell, source: .none)
        }
        // Claude is decided for the pane whose screen was read: a shell that prints a numbered list
        // is not a Claude menu, even when another pane of the session runs Claude.
        guard looksLikeClaude(pane.command) || snapshot.claudeIDs[pane.pid] != nil else {
            return claude ? .unknown : SessionStatus(state: .shell, source: .pane)
        }
        if showsQuestion(screen) { return SessionStatus(state: .needsInput, source: .pane) }
        return SessionStatus(state: .yourTurn, source: .pane)
    }

    private static func rank(_ state: SessionState) -> Int {
        priority.firstIndex(of: state) ?? priority.count
    }

    /// A Claude Code menu (the same test as `ScreenWatch`), or the folder trust question, which has
    /// no numbers and so is not a `ClaudeMenu`.
    static func showsQuestion(_ screen: [String]) -> Bool {
        if ClaudeMenu(screen: screen) != nil { return true }
        return screen.contains { $0.contains("I trust this folder") || $0.contains("trust the files in this folder") }
    }

    /// tmux names the pane's foreground process. Claude Code shows as `claude` or as its version.
    static func looksLikeClaude(_ command: String) -> Bool {
        command == "claude" || command.wholeMatch(of: #/\d+\.\d+\.\d+/#) != nil
    }
}
