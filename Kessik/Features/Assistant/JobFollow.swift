import Foundation

/// Keeps a job card and the job sheet in step with the job while they are on screen (item 122).
/// The chat reads a card only when the chat loads, so a job that started to wait for a permission
/// answer kept its "Working" card until the next load. While a job runs or waits, the card and the
/// sheet read the card again every few seconds with the read-only `card` verb, and, while it waits,
/// read what the job asks from its tmux pane over the admin login. Neither read changes anything.
enum JobFollow {
    static let interval: Duration = .seconds(3)

    /// The `card` verb's reply.
    struct CardReply: Decodable { var card: Assistant.Card? }

    /// True while the job can still change state on its own: it starts, works or waits.
    static func follows(status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage == .starting || stage == .working || stage == .waiting
    }

    /// The newest card: the read one when there is one, else the card the chat holds.
    static func current(_ card: Assistant.Card, read: Assistant.Card?) -> Assistant.Card {
        guard let read, read.id == card.id else { return card }
        return read
    }

    /// The status to show. A working job whose pane shows a question waits, even before the Mac's
    /// event says so: the pane is the newer of the two.
    static func status(_ status: String, asks: Bool) -> String {
        asks && JobLook(status: status).stage == .working ? "waiting" : status
    }

    /// The screen of the job's pane, read only. Wrapped lines are joined (`-J`).
    static func paneCommand(session: String) -> String {
        Tmux.pathPrefix + "tmux capture-pane -p -J -t \(Tmux.quote("=" + session + ":")) 2>/dev/null; true"
    }
}

/// What a waiting job asks, read from the permission menu at the bottom of its pane:
///
///     ────────────────────────────
///      Bash command
///      Append line to README.md and show result
///     ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
///      │ printf 'hello' >> README.md && tail
///      │  -n 3 README.md
///     ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
///      Do you want to proceed?
///      ❯ 1. Yes
///
/// The lines between the solid rule and option 1 are the ask. Lines in a `│` box are one command,
/// so they join into one line.
struct JobAsk: Equatable {
    /// The ask, line by line: for example "Bash command", "Append line to README.md and show
    /// result", "printf 'hello' >> README.md && tail -n 3 README.md", "Do you want to proceed?".
    var lines: [String]
    /// The command in the box, when the ask has one.
    var command: String?
    /// The question right above the options, such as "Do you want to proceed?".
    var question: String?

    /// One line for the card: the command when there is one, else the question.
    var summary: String {
        if let command { return "run \(command)?" }
        return question ?? lines.last ?? ""
    }

    static let solidRule: Set<Character> = ["─", "━", "═"]
    static let dashedRule: Set<Character> = ["╌", "┄", "-"]
    /// At most this many lines above option 1 belong to the ask.
    static let maxLines = 16

    /// Nil when the pane shows no numbered menu that waits for an answer.
    init?(screen text: String) {
        let screen = text.components(separatedBy: "\n")
        guard let menu = ClaudeMenu(screen: screen),
              let first = screen.lastIndex(where: { Self.isFirstOption(Self.unmarked($0)) }) else { return nil }
        var found: [String] = []
        var command: [String] = []
        var commands: [String] = []
        var index = first - 1
        func closeBox() {
            if !command.isEmpty { found.insert(command.joined(separator: " "), at: 0); commands.insert(command.joined(separator: " "), at: 0) }
            command = []
        }
        while index >= 0, first - index <= Self.maxLines {
            let raw = screen[index].trimmingCharacters(in: .whitespaces)
            if !raw.isEmpty, raw.allSatisfy({ Self.solidRule.contains($0) }) { break }
            if raw.hasPrefix("│") {
                let part = raw.dropFirst().trimmingCharacters(in: .whitespaces)
                if !part.isEmpty { command.insert(part, at: 0) }
            } else {
                closeBox()
                if !raw.isEmpty, !raw.allSatisfy({ Self.dashedRule.contains($0) }) { found.insert(raw, at: 0) }
            }
            index -= 1
        }
        closeBox()
        guard !found.isEmpty || menu.question != nil else { return nil }
        lines = found.isEmpty ? [menu.question ?? ""] : found
        self.command = commands.first
        question = menu.question
    }

    private static func unmarked(_ line: String) -> String {
        line.trimmingCharacters(in: CharacterSet(charactersIn: "│ ❯"))
    }

    private static func isFirstOption(_ line: String) -> Bool {
        line.hasPrefix("1. ")
    }
}
