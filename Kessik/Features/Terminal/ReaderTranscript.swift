import Foundation

/// One piece of a Claude Code conversation, as the reader shows it: what you typed, what Claude
/// said, one tool call, or a short note.
struct ReaderBlock: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case prompt, reply, tool, note
    }

    let id: String
    let kind: Kind
    /// The prompt, the reply in markdown, the note, or a tool call's title.
    var text: String
    /// A tool call's input: the command, the path or the fields.
    var detail = ""
    /// A tool call's output, once it has one.
    var result: String?
    var failed = false
}

/// The conversation of one Claude Code session, read from its transcript file on the Mac.
///
/// Claude Code draws on the alternate screen, so tmux holds no history for it and the screen shows
/// only the last few lines. The transcript file has every message as one JSON object per line.
/// Its format is Claude Code's own and can change: a line this cannot read is left out, and the
/// terminal is always one tap away.
struct ReaderTranscript: Equatable, Sendable {
    /// Blocks kept. Older ones go, so a long session does not slow the list.
    static let maxBlocks = 400
    /// Characters of one tool input or output kept.
    static let maxDetail = 4000

    private(set) var blocks: [ReaderBlock] = []
    private var seen: Set<String> = []

    /// Adds the messages in `lines`, one JSON object per line, oldest first.
    mutating func append(lines: String) {
        for line in lines.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let entry = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }
            append(entry)
        }
        if blocks.count > Self.maxBlocks {
            blocks.removeFirst(blocks.count - Self.maxBlocks)
        }
    }

    private mutating func append(_ entry: [String: Any]) {
        // A sidechain is a subagent's own conversation. Its result shows as the Agent tool's output.
        guard entry["isSidechain"] as? Bool != true,
              let type = entry["type"] as? String, type == "user" || type == "assistant",
              let message = entry["message"] as? [String: Any],
              let uuid = entry["uuid"] as? String
        else { return }
        let meta = entry["isMeta"] as? Bool == true || entry["isCompactSummary"] as? Bool == true

        let parts: [[String: Any]]
        if let text = message["content"] as? String {
            parts = [["type": "text", "text": text]]
        } else {
            parts = message["content"] as? [[String: Any]] ?? []
        }
        for (index, part) in parts.enumerated() {
            let id = "\(uuid)-\(index)"
            switch part["type"] as? String {
            case "text":
                guard !meta, let text = part["text"] as? String else { continue }
                if type == "assistant" {
                    add(ReaderBlock(id: id, kind: .reply, text: text.trimmingCharacters(in: .whitespacesAndNewlines)))
                } else if let typed = Self.typed(text) {
                    add(ReaderBlock(id: id, kind: typed.note ? .note : .prompt, text: typed.text))
                }
            case "image":
                if type == "user", !meta { add(ReaderBlock(id: id, kind: .note, text: "Image")) }
            case "tool_use":
                guard let name = part["name"] as? String else { continue }
                let tool = Self.tool(name: name, input: part["input"] as? [String: Any] ?? [:])
                add(ReaderBlock(id: part["id"] as? String ?? id, kind: .tool, text: tool.title, detail: tool.detail))
            case "tool_result":
                guard let target = part["tool_use_id"] as? String,
                      let at = blocks.lastIndex(where: { $0.id == target }) else { continue }
                blocks[at].result = Self.clip(Self.resultText(part["content"]))
                blocks[at].failed = part["is_error"] as? Bool == true
            default:
                continue
            }
        }
    }

    private mutating func add(_ block: ReaderBlock) {
        guard !block.text.isEmpty, seen.insert(block.id).inserted else { return }
        blocks.append(block)
    }

    // MARK: What you typed

    /// The text of a user line as you typed it. Claude Code wraps a slash command in tags and adds
    /// lines of its own, such as a command's output. Nil for a line that is not yours.
    static func typed(_ raw: String) -> (text: String, note: Bool)? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name = tag("command-name", in: text) {
            let arguments = tag("command-args", in: text) ?? ""
            return ((name + " " + arguments).trimmingCharacters(in: .whitespaces), false)
        }
        if text.hasPrefix("[Request interrupted") { return ("You stopped Claude.", true) }
        // Other tagged blocks are the harness's: a reminder, a command's output, a task notice.
        // One can come before what you typed, so each goes and the rest stays.
        while let open = text.prefixMatch(of: leadingTag) {
            guard let close = text.range(of: "</\(open.1)>") else { return nil }
            text = text[close.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.isEmpty || text.hasPrefix("<") ? nil : (text, false)
    }

    private static let leadingTag = #/<([A-Za-z][A-Za-z0-9-]*)[^>]*>/#

    private static func tag(_ name: String, in text: String) -> String? {
        guard let open = text.range(of: "<\(name)>"),
              let close = text.range(of: "</\(name)>", range: open.upperBound..<text.endIndex)
        else { return nil }
        return String(text[open.upperBound..<close.lowerBound])
    }

    // MARK: Tool calls

    /// A short title in plain words and the input worth showing when the row opens.
    static func tool(name: String, input: [String: Any]) -> (title: String, detail: String) {
        func string(_ key: String) -> String? { input[key] as? String }
        let file = string("file_path").map { ($0 as NSString).lastPathComponent }
        switch name {
        case "Bash":
            return (string("description") ?? "Run a command", clip(string("command") ?? ""))
        case "Read":
            return ("Read \(file ?? "a file")", string("file_path") ?? "")
        case "Write":
            return ("Write \(file ?? "a file")", clip(string("content") ?? ""))
        case "Edit", "MultiEdit", "NotebookEdit":
            let old = string("old_string").map { prefixed($0, with: "- ") } ?? ""
            let new = string("new_string").map { prefixed($0, with: "+ ") } ?? ""
            return ("Edit \(file ?? "a file")", clip([old, new].filter { !$0.isEmpty }.joined(separator: "\n")))
        case "Grep", "Glob":
            return ("Search for \(string("pattern") ?? "text")", string("path") ?? "")
        case "Agent", "Task":
            return ("Agent: \(string("description") ?? "a task")", clip(string("prompt") ?? ""))
        case "TodoWrite":
            let todos = (input["todos"] as? [[String: Any]] ?? []).compactMap { $0["content"] as? String }
            return ("Update the task list", clip(todos.map { "- " + $0 }.joined(separator: "\n")))
        case "AskUserQuestion":
            let questions = (input["questions"] as? [[String: Any]] ?? []).compactMap { $0["question"] as? String }
            return ("Ask you a question", questions.joined(separator: "\n"))
        case "WebFetch", "WebSearch":
            return (name == "WebFetch" ? "Read a web page" : "Search the web", string("url") ?? string("query") ?? "")
        default:
            // "mcp__server__tool" reads as "tool (server)".
            let pieces = name.components(separatedBy: "__")
            let title = pieces.count == 3 && pieces[0] == "mcp" ? "\(pieces[2]) (\(pieces[1]))" : name
            let fields = input.keys.sorted().map { "\($0): \(input[$0].map { "\($0)" } ?? "")" }
            return (title, clip(fields.joined(separator: "\n")))
        }
    }

    private static func prefixed(_ text: String, with mark: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { mark + $0 }.joined(separator: "\n")
    }

    /// A tool result is plain text, or a list of parts where only the text parts can show.
    private static func resultText(_ content: Any?) -> String {
        if let text = content as? String { return text }
        let parts = content as? [[String: Any]] ?? []
        return parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    private static func clip(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > maxDetail ? trimmed.prefix(maxDetail) + "\n…" : trimmed
    }
}

/// The command that finds the transcript of the Claude Code session in a tmux pane and prints its
/// new messages, and the reading of what it prints.
enum ReaderSource {
    static let marker = "KESSIK-READER"
    /// Bytes of the file read the first time. A transcript holds much more than messages, so this
    /// is only the last part of a long session.
    static let firstWindow = 3_000_000
    /// A longer line is a very large tool result. It is left out, so one line cannot fill the reply.
    static let maxLine = 300_000
    static let maxBytes = 6 * 1024 * 1024

    struct Reply: Equatable {
        let sessionID: String
        /// The size of the file when it was read: the offset for the next read.
        let size: Int
        /// Claude Code's own state word, such as "busy" or "idle".
        let status: String
        /// The lines start again from the first window, so what the reader holds must go first.
        let fresh: Bool
        let lines: String
    }

    /// Claude Code keeps one small file per running process in `~/.claude/sessions`, named by the
    /// process id, with the id of its conversation. The pane's process is Claude Code itself when
    /// tmux started it, or a shell with Claude Code as its child. With the id known, the next read
    /// starts at `offset`; after `/clear` or a resume the id differs and the read starts again.
    ///
    /// awk keeps only message lines. They start with `{"parentUuid"` and hold `"message":` in their
    /// first keys; the other lines are records of requests and file history.
    static func command(session name: String, sessionID: String?, offset: Int) -> String {
        let script = #"""
        p=$(tmux display -p -t \#(Tmux.quote("=" + name + ":")) '#{pane_pid}' 2>/dev/null) || { echo "\#(marker) none"; exit 0; }
        d="$HOME/.claude/sessions"; f="$d/$p.json"
        [ -f "$f" ] || for c in $(ps -ax -o pid=,ppid= | awk -v p="$p" '$2 == p { print $1 }'); do [ -f "$d/$c.json" ] && { f="$d/$c.json"; break; }; done
        [ -f "$f" ] || { echo "\#(marker) none"; exit 0; }
        id=$(sed -n 's/.*"sessionId":"\([^"]*\)".*/\1/p' "$f" | head -1)
        st=$(sed -n 's/.*"status":"\([^"]*\)".*/\1/p' "$f" | head -1)
        t=$(ls "$HOME"/.claude/projects/*/"$id".jsonl 2>/dev/null | head -1)
        [ -n "$t" ] || { echo "\#(marker) none"; exit 0; }
        s=$(($(wc -c < "$t"))); o=\#(offset); fresh=0; skip=0
        if [ "$id" != \#(Tmux.quote(sessionID ?? "")) ] || [ "$o" -gt "$s" ]; then
          fresh=1; o=$((s - \#(firstWindow)))
          if [ "$o" -gt 0 ]; then skip=1; else o=0; fi
        fi
        echo "\#(marker) $id $s ${st:-unknown} $fresh"
        tail -c +$((o + 1)) "$t" | head -c $((s - o)) | awk -v skip="$skip" 'NR > skip && length($0) < \#(maxLine) && /^\{"parentUuid"/ && index(substr($0, 1, 400), "\"message\":")'
        """#
        return Tmux.pathPrefix + "/bin/sh -c " + Tmux.quote(script)
    }

    /// Nil when the pane does not run Claude Code, or the output is not this command's.
    static func parse(_ output: String) -> Reply? {
        let (head, lines) = output.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).pair
        let fields = head.split(separator: " ").map(String.init)
        guard fields.count == 5, fields[0] == marker, let size = Int(fields[2]) else { return nil }
        return Reply(sessionID: fields[1], size: size, status: fields[3], fresh: fields[4] == "1", lines: lines)
    }
}

private extension Array where Element == Substring {
    var pair: (String, String) { (first.map(String.init) ?? "", count > 1 ? String(self[1]) : "") }
}
