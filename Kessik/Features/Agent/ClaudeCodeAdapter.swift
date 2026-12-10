import Foundation

// The Claude Code chat adapter (item 76, answer 6 way (a)). It maps one channel's chat to one Claude
// Code session in a repository folder on a Mac the user chose, over the app's one SSH layer, with no
// server on the Mac. It is an `AgentTransport`: it answers the chat verbs of the open agent protocol
// (docs/agent-protocol.md) itself, so the client of item 75 (`AgentClient`) and the chat screen work
// with it unchanged: the same caps, grammar checks, verbatim text, reconnect check and Chat gate.
//
// One message is one detached run of Claude Code in print mode on the Mac:
//
//     claude -p --output-format stream-json --verbose --permission-mode <plan|acceptEdits>
//            --permission-prompts none --setting-sources user --strict-mcp-config --restricted
//            --disable-slash-commands [--resume <session uuid>] -- <message>
//
// With `-p` Claude Code skips its folder trust question, so the repository's own settings, hooks and
// MCP servers are never loaded (`--setting-sources user`, `--strict-mcp-config`), and `--restricted`
// takes away the tools that run commands or code. The message goes to the Mac as base64 and is decoded
// there into one argument after `--`. Every other value is a fixed form or a quoted value. No user text
// reaches a shell unquoted. The adapter never passes a flag that skips permission checks, and nothing
// here approves a permission request: one the mode refuses shows in the chat as Kessik's own words.
// Kessik never reads Claude Code's credentials; it learns "not signed in" only from the run's result.

/// Fixed lines the chat shows. The text of Claude Code's errors is never shown.
enum ClaudeCodeLines {
    static let name = "Claude Code"
    /// The data statement. Claude Code sends the chat and the files it reads to its model service.
    static let dataNote = "Claude Code runs on this Mac and sends your messages and the files it reads to Anthropic, under your own account. Kessik sends nothing anywhere else."
    static let notInstalled = "Claude Code is not installed on this Mac, or Kessik cannot find it. Install it at the Mac, then try again."
    static let notSignedIn = "Claude Code is not signed in on this Mac. Sign in at the Mac, then try again."
    static let noFolder = "The folder of this chat is not on the Mac. Choose the folder again in the Claude Code settings."
    static let noStart = "Kessik could not start Claude Code on this Mac. Try again."
    static let unreadable = "Claude Code sent an answer that Kessik cannot read. Try again, or open the session at the Mac."
    static let noSession = "Claude Code could not find the earlier session of this chat. Start a new chat."
    static let failed = "Claude Code could not answer that. Try again, or open the session at the Mac."
    static let lost = "Kessik lost track of this answer. Open the session at the Mac to see it."
    static let timedOut = "Claude Code worked for 30 minutes without an answer, so Kessik stopped it. Try a smaller question."
    static let emptyAnswer = "Claude Code finished with no text."

    /// A permission request that the mode refused, in Kessik's words. The chat has no approve button.
    static func refused(tool: String?) -> String {
        if tool == "ExitPlanMode" {
            return "Claude Code has a plan and asked to start on it. This chat is read only, so it did not start. To let it start, run Claude Code at the Mac or in a terminal session."
        }
        let name = tool ?? "a tool"
        return "Claude Code asked to use \(name). The mode of this chat does not allow it, and the chat cannot approve it. To allow it, run Claude Code at the Mac or in a terminal session."
    }
}

// MARK: Commands

/// The commands the adapter sends to the Mac, each a fixed form with quoted values.
enum ClaudeCodeCommand {
    static let marker = "__KESSIK_CC_"
    static let noClaude = marker + "NO_CLAUDE__"
    static let noFolder = marker + "NO_FOLDER__"
    static let version = marker + "VERSION__"
    static let started = marker + "STARTED__"
    static let busy = marker + "BUSY__"
    static let running = marker + "RUNNING__"
    static let done = marker + "DONE__"
    static let timedOut = marker + "TIMEOUT__"
    static let signIn = marker + "SIGNIN__"
    static let result = marker + "RESULT__"
    static let gone = marker + "GONE__"
    static let noTemp = marker + "NO_TEMP__"

    /// The longest a run may work on the Mac, in seconds. A watchdog on the Mac stops it after this.
    static let runLimit = 30 * 60
    /// Run folders older than this, in minutes, are removed by the next start.
    static let folderLife = 24 * 60

    /// Runs a script in the Mac's own login shell, as `Tmux.startDetachedCommand` does, so `claude`
    /// is on the `PATH` the user set. The login shell hands the script to `sh`. Shell noise from the
    /// user's startup files is ignored: the adapter reads only its own marker lines.
    static func wrap(_ script: String) -> String {
        #""${SHELL:-/bin/sh}" -ilc "# + Tmux.quote("exec /bin/sh -c " + Tmux.quote(script))
    }

    /// The capability check of this agent kind: Claude Code answers `--version`, and the folder exists.
    static func check(folder: String) -> String {
        wrap("""
        command -v claude >/dev/null 2>&1 || { echo \(noClaude); exit 0; }
        [ -d \(Tmux.quote(folder)) ] || { echo \(noFolder); exit 0; }
        v=$(claude --version 2>/dev/null | head -n 1)
        echo "\(version) $v"
        """)
    }

    /// The fixed arguments of one run, in order, ending with `--`. The message follows as one argument.
    static func arguments(mode: ClaudeCodeMode, sessionID: String?) -> [String] {
        var args = ["-p", "--output-format", "stream-json", "--verbose",
                    "--permission-mode", mode.rawValue, "--permission-prompts", "none",
                    "--setting-sources", "user", "--strict-mcp-config", "--restricted", "--disable-slash-commands"]
        if let session = sessionID.flatMap(ClaudeCodeChannel.validSession) {
            args += ["--resume", session]
        }
        return args + ["--"]
    }

    /// The message as base64: only letters, digits, `+`, `/` and `=`, so no length or character of the
    /// text can break the command. The Mac decodes it into one argument.
    static func encoded(_ text: String) -> String {
        Data(text.utf8).base64EncodedString()
    }

    /// The folders of runs on the Mac: the user's own private temporary folder, never the repository.
    /// Without it the command stops: there is no fallback to a folder other users share.
    private static func runFolders(_ run: UUID, missing: String) -> String {
        """
        base=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)
        [ -n "$base" ] || { echo \(missing); exit 0; }
        root="${base%/}/kessik-claude"
        d="$root/\(run.uuidString.lowercased())"
        """
    }

    /// Removes the folder of a run whose answer was read on an earlier poll.
    private static func forgetLine(_ forget: UUID?) -> String {
        forget.map { #"rm -rf "$root/"# + $0.uuidString.lowercased() + #"""# } ?? ":"
    }

    /// What runs Claude Code on the Mac. It writes the stream to `out` and the exit status to
    /// `status`. A watchdog checks every 5 seconds and stops a run after `runLimit` seconds, marking it
    /// with `timeout`, and only when the process is still Claude Code. The watchdog ends with the run.
    static let child = """
    d="$1"; shift
    claude "$@" > "$d/out" 2> "$d/err" < /dev/null &
    p=$!
    (
      i=0
      while [ "$i" -lt \(runLimit) ] && [ ! -f "$d/status" ]; do sleep 5; i=$((i + 5)); done
      if [ ! -f "$d/status" ] && ps -p "$p" -o command= 2>/dev/null | grep -q claude; then
        : > "$d/timeout"
        kill "$p"
      fi
    ) >/dev/null 2>&1 &
    w=$!
    wait "$p"
    echo "$?" > "$d/status"
    kill "$w" 2>/dev/null
    """

    /// Starts one run in the background and returns at once. A run of the same session that still
    /// works on the Mac makes it answer busy, so one session never has two runs.
    static func start(folder: String, run: UUID, mode: ClaudeCodeMode, sessionID: String?, text: String,
                      forget: UUID? = nil) -> String {
        let session = sessionID.flatMap(ClaudeCodeChannel.validSession)
        let args = arguments(mode: mode, sessionID: session).map(Tmux.quote).joined(separator: " ")
        let sameSession = session.map { session in
            """
            for f in $(find "$root" -mindepth 2 -maxdepth 2 -name session -mmin -\(runLimit / 60 + 1) 2>/dev/null); do
              r=$(dirname "$f")
              [ -f "$r/status" ] || [ "$(cat "$f")" != \(Tmux.quote(session)) ] || { echo \(busy); exit 0; }
            done
            """
        } ?? ":"
        let mark = session.map { #"printf '%s' "# + Tmux.quote($0) + #" > "$d/session""# } ?? ":"
        let message = Tmux.quote(encoded(text))
        return wrap("""
        umask 077
        \(runFolders(run, missing: noTemp))
        \(forgetLine(forget))
        find "$root" -mindepth 1 -maxdepth 1 -type d -mmin +\(folderLife) -exec rm -rf {} + 2>/dev/null
        cd \(Tmux.quote(folder)) 2>/dev/null || { echo \(noFolder); exit 0; }
        command -v claude >/dev/null 2>&1 || { echo \(noClaude); exit 0; }
        \(sameSession)
        m=$(printf '%s' \(message) | base64 -d 2>/dev/null || printf '%s' \(message) | base64 -D 2>/dev/null) || exit 0
        [ -n "$m" ] || exit 0
        mkdir -p "$d" || exit 0
        \(mark)
        nohup /bin/sh -c \(Tmux.quote(child)) sh "$d" \(args) "$m" >/dev/null 2>&1 &
        echo \(started)
        """)
    }

    /// Reads where a run is. While it runs: the newest tool name only. When it ended: the exit status,
    /// a timeout mark, a count of sign-in words in its error stream (never the text), and the one
    /// result line of the stream. The run folder stays, so a lost reply can be read again; a later
    /// command removes it (`forget`).
    static func poll(run: UUID, forget: UUID? = nil) -> String {
        wrap("""
        \(runFolders(run, missing: gone))
        \(forgetLine(forget))
        [ -d "$d" ] || { echo \(gone); exit 0; }
        if [ -f "$d/status" ]; then
          echo "\(done) $(head -c 8 "$d/status" | tr -cd '0-9')"
          [ -f "$d/timeout" ] && echo \(timedOut)
          echo "\(signIn) $(grep -ci -e 'log in' -e 'login' -e 'not logged' -e 'api key' -e 'authenticat' "$d/err" 2>/dev/null)"
          echo \(result)
          grep '"type":"result"' "$d/out" | tail -n 1
        else
          t=$(grep -o '"name":"[A-Za-z0-9_]*"' "$d/out" 2>/dev/null | tail -n 1 | cut -d '"' -f 4)
          echo "\(running) $t"
        fi
        """)
    }
}

// MARK: Outputs

/// What one run came to.
enum ClaudeCodeOutcome: Equatable {
    /// Claude Code answered. `notes` are Kessik's own lines for refused permission requests.
    case answer(text: String, sessionID: String?, notes: [String])
    /// The run failed. The line is one of `ClaudeCodeLines`.
    case failed(String)
}

/// Where a run is, read from the output of `ClaudeCodeCommand.poll`.
enum ClaudeCodePoll: Equatable {
    /// It runs. The activity is a label of the protocol's fixed set, never model text.
    case running(activity: String)
    case finished(ClaudeCodeOutcome)
    /// The run folder is gone: the Mac removed it, or it never started.
    case gone
}

/// Parsers for the Mac's replies, as plain functions.
enum ClaudeCodeOutput {
    /// The text after a marker, on the first line that starts with it.
    static func value(of marker: String, in output: String) -> String? {
        for line in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(marker) {
                return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    /// The version number from `claude --version`, or nil when the reply is not one.
    static func version(_ output: String) -> String? {
        guard let text = value(of: ClaudeCodeCommand.version, in: output),
              let range = text.range(of: #"^[0-9]+\.[0-9]+(\.[0-9]+)?"#, options: .regularExpression) else { return nil }
        return String(text[range])
    }

    /// The protocol's activity label for a Claude Code tool name. The name only picks a label; it is
    /// never shown.
    static func activity(tool: String) -> String {
        switch tool {
        case "": "thinking"
        case "Read", "WebFetch", "NotebookRead": "reading"
        case "Grep", "Glob", "WebSearch", "ToolSearch", "LS": "searching"
        case "Edit", "Write", "MultiEdit", "NotebookEdit": "saving"
        case "TodoWrite", "ExitPlanMode": "thinking"
        default: "working"
        }
    }

    /// A tool name is shown only when it is a plain identifier.
    static func shownTool(_ name: Any?) -> String? {
        guard let name = name as? String,
              name.range(of: #"^[A-Za-z0-9_]{1,40}$"#, options: .regularExpression) != nil else { return nil }
        return name
    }

    static func poll(_ output: String) -> ClaudeCodePoll {
        if value(of: ClaudeCodeCommand.gone, in: output) != nil { return .gone }
        if let tool = value(of: ClaudeCodeCommand.running, in: output) {
            return .running(activity: activity(tool: tool))
        }
        guard value(of: ClaudeCodeCommand.done, in: output) != nil else { return .finished(.failed(ClaudeCodeLines.unreadable)) }
        let signInWords = Int(value(of: ClaudeCodeCommand.signIn, in: output) ?? "") ?? 0
        let lines = output.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        guard let start = lines.firstIndex(where: { $0.hasPrefix(ClaudeCodeCommand.result) }),
              let line = lines[(start + 1)...].first(where: { $0.hasPrefix("{") }) else {
            if value(of: ClaudeCodeCommand.timedOut, in: output) != nil { return .finished(.failed(ClaudeCodeLines.timedOut)) }
            return .finished(.failed(signInWords > 0 ? ClaudeCodeLines.notSignedIn : ClaudeCodeLines.unreadable))
        }
        return .finished(outcome(resultLine: line))
    }

    /// Reads the one `result` event of the stream. Only `result` (on success), `session_id` and the
    /// tool names of `permission_denials` are used. Error text only picks one of Kessik's lines.
    static func outcome(resultLine line: String) -> ClaudeCodeOutcome {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["type"] as? String == "result" else { return .failed(ClaudeCodeLines.unreadable) }
        // JSONDecoder reads `is_error` strictly: only the JSON values true and false pass, never 0 or 1.
        struct Flags: Decodable { var isError: Bool }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let isError = (try? decoder.decode(Flags.self, from: data))?.isError else { return .failed(ClaudeCodeLines.unreadable) }
        if isError {
            if object["startup_failure_reason"] as? String == "resume_target_not_found" { return .failed(ClaudeCodeLines.noSession) }
            let words = ([object["result"] as? String] + ((object["errors"] as? [Any]) ?? []).map { $0 as? String })
                .compactMap { $0?.lowercased() }.joined(separator: " ")
            let signIn = ["log in", "login", "not logged", "api key", "authenticat", "oauth"].contains { words.contains($0) }
            return .failed(signIn ? ClaudeCodeLines.notSignedIn : ClaudeCodeLines.failed)
        }
        guard let text = object["result"] as? String else { return .failed(ClaudeCodeLines.unreadable) }
        let session = (object["session_id"] as? String).flatMap(ClaudeCodeChannel.validSession)
        var notes: [String] = []
        for denial in (object["permission_denials"] as? [Any]) ?? [] {
            let note = ClaudeCodeLines.refused(tool: shownTool((denial as? [String: Any])?["tool_name"]))
            if !notes.contains(note) { notes.append(note) }
        }
        return .answer(text: text, sessionID: session, notes: notes)
    }
}

// MARK: Adapter

/// One channel's chat with Claude Code, as an agent the protocol client can speak to.
@MainActor
final class ClaudeCodeAdapter: AgentTransport {
    /// The SSH layer: the saved Mac's own login, through item 75's transport.
    let shell: AgentTransport
    /// The channel. It is read again from the store before each run, so a mode, a session or a
    /// running turn that changed elsewhere applies here too.
    private(set) var channel: ClaudeCodeChannel
    private let store: ClaudeCodeStore?

    private struct Message {
        var id: Int
        var role: String
        var text: String
    }

    private struct Turn {
        var id: Int
        var conv: Int
        var status: String
        var activity: String?
        var run: UUID
        var started: Date
    }

    /// The conversation on show. One Claude Code session is one conversation.
    private(set) var conv: Int?
    private var nextConv = 1
    private var messages: [Message] = []
    private var turns: [Int: Turn] = [:]
    private var nextID = 1
    /// The turn whose run has not ended.
    private var running: Int?

    /// For tests.
    var now: () -> Date = Date.init
    var makeRun: () -> UUID = UUID.init
    /// A run older than this no longer blocks a new message. The Mac stops it at the same age.
    static let staleAfter = TimeInterval(ClaudeCodeCommand.runLimit)
    /// The cap on what a command on the Mac may print.
    static let shellCap = AgentWire.replyCap

    init(shell: AgentTransport, channel: ClaudeCodeChannel, store: ClaudeCodeStore?) {
        self.shell = shell
        self.channel = channel
        self.store = store
        if channel.sessionID != nil || channel.pendingRun != nil {
            conv = nextConv
            nextConv += 1
        }
        adoptPending()
    }

    /// The adapter for the saved main channel, when Chat is set to Claude Code on this Mac for this
    /// user. `AgentChatModel.liveTransport` calls this first.
    static func live(mac: Host, user: String, defaults: UserDefaults) -> ClaudeCodeAdapter? {
        let store = ClaudeCodeStore(defaults: defaults)
        guard let channel = store.channel(), channel.macID == mac.id, channel.user == user else { return nil }
        return ClaudeCodeAdapter(shell: SSHAgentTransport(mac: mac, user: user), channel: channel, store: store)
    }

    func connect() async throws -> Int { try await shell.connect() }

    func close() { shell.close() }

    func run(_ line: String, maxBytes: Int) async throws -> Data {
        let reply: [String: Any]
        if let request = Request(line) {
            switch request.verb {
            case "hello": reply = try await hello()
            case "health": reply = ["ok": true, "health": ["status": "ok", "detail": "Ready"]]
            case "convs": reply = convs()
            case "conv": reply = conversation(request.numbers)
            case "send": reply = try await send(request.payload)
            case "turn": reply = try await turn(request.numbers)
            default: reply = Self.refusal("unknown-verb")
            }
        } else {
            reply = Self.refusal("bad-request")
        }
        let data = try JSONSerialization.data(withJSONObject: reply, options: [.sortedKeys])
        guard data.count <= maxBytes else { throw AgentError.tooLarge }
        return data
    }

    // MARK: Verbs

    private func hello() async throws -> [String: Any] {
        reloadChannel()
        let output = try await shellRun(ClaudeCodeCommand.check(folder: channel.folder))
        if ClaudeCodeOutput.value(of: ClaudeCodeCommand.noFolder, in: output) != nil {
            throw AgentError.offline(ClaudeCodeLines.noFolder)
        }
        guard ClaudeCodeOutput.version(output) != nil else { throw AgentError.offline(ClaudeCodeLines.notInstalled) }
        return ["ok": true, "protocol": AgentWire.protocolName, "version": 1, "name": ClaudeCodeLines.name,
                "groups": [AgentWire.chatGroup], "verbs": AgentWire.chatVerbs,
                "limits": ["request": AgentWire.requestCap, "text": AgentWire.textCap, "reply": AgentWire.replyCap],
                "data": ["leaves_machine": true, "note": ClaudeCodeLines.dataNote]]
    }

    private func convs() -> [String: Any] {
        guard let conv else { return ["ok": true, "convs": []] }
        return ["ok": true, "convs": [["id": conv, "title": String(channel.folderName.prefix(AgentWire.titleLength))]]]
    }

    private func conversation(_ numbers: [Int]) -> [String: Any] {
        guard let id = numbers.first, id == conv, numbers.count <= 2 else { return Self.refusal("not-found") }
        let after = numbers.count == 2 ? numbers[1] : 0
        let newer = messages.filter { $0.id > after }
        let page = newer.prefix(AgentWire.messagesPerPage)
        var reply: [String: Any] = ["ok": true, "more": newer.count > page.count,
                                    "messages": page.map { ["id": $0.id, "role": $0.role, "text": $0.text] }]
        if let latest = turns.values.filter({ $0.conv == id }).max(by: { $0.id < $1.id }) {
            reply["turn"] = Self.encode(latest)
        }
        return reply
    }

    private func send(_ payload: [String: Any]?) async throws -> [String: Any] {
        guard let payload, let text = payload["text"] as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return Self.refusal("bad-request") }
        let asked = payload["conv"] as? Int
        if asked == nil && !(payload["conv"] is NSNull) { return Self.refusal("bad-request") }
        if let asked, asked != conv { return Self.refusal("not-found") }
        // A run that has not ended, here or saved by an earlier adapter, blocks the next message. Look
        // once: it may have ended meanwhile.
        reloadChannel()
        adoptPending()
        if let busy = running, let turn = turns[busy] {
            if now().timeIntervalSince(turn.started) < Self.staleAfter {
                _ = try? await poll(busy)
                if running != nil { return Self.refusal("busy") }
            } else {
                end(busy, status: "error", read: true)
            }
        }
        if asked == nil {
            // A new chat is a new Claude Code session.
            channel.sessionID = nil
            updateStore { $0.sessionID = nil }
        }
        let run = makeRun()
        let forget = channel.readRun
        let command = ClaudeCodeCommand.start(folder: channel.folder, run: run, mode: channel.mode,
                                              sessionID: channel.sessionID, text: text, forget: forget)
        // The run is saved as pending before the command goes out. If the reply is lost, the run may
        // have started: the next look follows it, or finds it gone.
        let started = now()
        setPending(run, started: started)
        let output = try await shellRun(command)
        if forget != nil { setRead(nil) }
        guard ClaudeCodeOutput.value(of: ClaudeCodeCommand.started, in: output) != nil else {
            // The Mac answered and started nothing.
            setPending(nil, started: nil)
            if ClaudeCodeOutput.value(of: ClaudeCodeCommand.noFolder, in: output) != nil { throw AgentError.offline(ClaudeCodeLines.noFolder) }
            if ClaudeCodeOutput.value(of: ClaudeCodeCommand.noClaude, in: output) != nil { throw AgentError.offline(ClaudeCodeLines.notInstalled) }
            if ClaudeCodeOutput.value(of: ClaudeCodeCommand.busy, in: output) != nil { return Self.refusal("busy") }
            throw AgentError.offline(ClaudeCodeLines.noStart)
        }
        if asked == nil {
            conv = nextConv
            nextConv += 1
            messages = []
        }
        guard let conv else { return Self.refusal("internal") }
        let message = take()
        messages.append(Message(id: message, role: "user", text: text))
        let turn = take()
        turns[turn] = Turn(id: turn, conv: conv, status: "running", activity: "thinking", run: run, started: started)
        running = turn
        return ["ok": true, "conv": conv, "turn": turn, "message": message, "queued_behind": false]
    }

    private func turn(_ numbers: [Int]) async throws -> [String: Any] {
        guard numbers.count == 1, let id = numbers.first, turns[id] != nil else { return Self.refusal("not-found") }
        if running == id { try await poll(id) }
        guard let turn = turns[id] else { return Self.refusal("not-found") }
        return ["ok": true, "turn": Self.encode(turn)]
    }

    /// Reads a running turn once. A failed run ends the turn and throws its calm line, so the chat
    /// shows Kessik's words and not a general error.
    private func poll(_ id: Int) async throws {
        guard let turn = turns[id] else { return }
        let forget = channel.readRun == turn.run ? nil : channel.readRun
        let output = try await shellRun(ClaudeCodeCommand.poll(run: turn.run, forget: forget))
        if forget != nil { setRead(nil) }
        switch ClaudeCodeOutput.poll(output) {
        case .running(let activity):
            turns[id]?.activity = activity
        case .gone:
            end(id, status: "error", read: false)
            throw AgentError.offline(ClaudeCodeLines.lost)
        case .finished(.failed(let line)):
            end(id, status: "error", read: true)
            throw AgentError.offline(line)
        case .finished(.answer(let text, let session, let notes)):
            if let session {
                channel.sessionID = session
                updateStore { $0.sessionID = session }
            }
            if turn.conv == conv {
                let shown = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && notes.isEmpty ? ClaudeCodeLines.emptyAnswer : text
                if !shown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    messages.append(Message(id: take(), role: "assistant", text: shown))
                }
                for note in notes { messages.append(Message(id: take(), role: "assistant", text: note)) }
            }
            end(id, status: "done", read: true)
        }
    }

    // MARK: Helpers

    /// Follows a run that a saved channel says is still working, as a running turn of the current
    /// conversation. A run older than the limit is stopped on the Mac, so it only gets forgotten.
    private func adoptPending() {
        guard running == nil, let run = channel.pendingRun, !turns.values.contains(where: { $0.run == run }) else { return }
        let started = channel.pendingStarted ?? now()
        guard now().timeIntervalSince(started) < Self.staleAfter else {
            clearPending(read: run)
            return
        }
        if conv == nil {
            conv = nextConv
            nextConv += 1
        }
        guard let conv else { return }
        let turn = take()
        turns[turn] = Turn(id: turn, conv: conv, status: "running", activity: "thinking", run: run, started: started)
        running = turn
    }

    /// Ends a turn. `read` marks its run folder for removal by the next command.
    private func end(_ id: Int, status: String, read: Bool) {
        turns[id]?.status = status
        turns[id]?.activity = nil
        if running == id { running = nil }
        if let run = turns[id]?.run, channel.pendingRun == run || read {
            clearPending(read: read ? run : nil)
        }
    }

    private func clearPending(read: UUID?) {
        channel.pendingRun = nil
        channel.pendingStarted = nil
        if let read { channel.readRun = read }
        updateStore {
            $0.pendingRun = nil
            $0.pendingStarted = nil
            if let read { $0.readRun = read }
        }
    }

    private func setPending(_ run: UUID?, started: Date?) {
        channel.pendingRun = run
        channel.pendingStarted = started
        updateStore {
            $0.pendingRun = run
            $0.pendingStarted = started
        }
    }

    private func setRead(_ run: UUID?) {
        channel.readRun = run
        updateStore { $0.readRun = run }
    }

    private func take() -> Int {
        defer { nextID += 1 }
        return nextID
    }

    private func shellRun(_ command: String) async throws -> String {
        _ = try await shell.connect()
        let data = try await shell.run(command, maxBytes: Self.shellCap)
        guard let text = String(data: data, encoding: .utf8) else { throw AgentError.offline(ClaudeCodeLines.unreadable) }
        return text
    }

    /// Takes the saved channel's mode, session and runs, when the saved channel is still this one.
    private func reloadChannel() {
        guard let saved = store?.channel(channel.id), saved.macID == channel.macID, saved.folder == channel.folder else { return }
        channel.mode = saved.mode
        channel.sessionID = saved.sessionID
        channel.pendingRun = saved.pendingRun
        channel.pendingStarted = saved.pendingStarted
        channel.readRun = saved.readRun
    }

    private func updateStore(_ change: (inout ClaudeCodeChannel) -> Void) {
        guard let store, let saved = store.channel(channel.id), saved.macID == channel.macID, saved.folder == channel.folder else { return }
        store.update(channel.id, change)
    }

    private static func encode(_ turn: Turn) -> [String: Any] {
        var object: [String: Any] = ["id": turn.id, "conv_id": turn.conv, "status": turn.status]
        if let activity = turn.activity { object["activity"] = activity }
        return object
    }

    private static func refusal(_ code: String) -> [String: Any] {
        ["ok": false, "error": code, "code": code]
    }

    /// One request line of the protocol, read back: the verb, its numbers and its JSON payload.
    struct Request {
        var verb: String
        var numbers: [Int] = []
        var payload: [String: Any]?

        init?(_ line: String) {
            guard AgentRequest.matchesGrammar(line) else { return nil }
            var parts = line.split(separator: " ").map(String.init)
            verb = parts.removeFirst()
            if let last = parts.last, Int(last) == nil {
                parts.removeLast()
                var text = last.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                text += String(repeating: "=", count: (4 - text.count % 4) % 4)
                guard let data = Data(base64Encoded: text),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
                payload = object
            }
            let numbers = parts.compactMap(Int.init)
            guard numbers.count == parts.count else { return nil }
            self.numbers = numbers
        }
    }
}
