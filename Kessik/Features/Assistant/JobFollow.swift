import Foundation
import Observation

/// Keeps a job card and the job sheet in step with the job while they are on screen (item 122).
/// The chat reads a card only when the chat loads, so a job that started to wait for a permission
/// answer kept its "Working" card until the next load. While a job runs or waits, the card and the
/// sheet read the card again every few seconds with the read-only `card` verb, and, while it waits,
/// read what the job asks from its tmux pane over the admin login. Neither read changes anything.
enum JobFollow {
    /// The task id of a view's follow loop: whether it may run, and a count that starts a loop
    /// that stopped again.
    struct Key: Hashable {
        var runs: Bool
        var resume: Int
    }

    /// The `card` verb's reply.
    struct CardReply: Decodable { var card: Assistant.Card? }

    /// True while the job can still change state on its own: it starts, works or waits.
    static func follows(status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage == .starting || stage == .working || stage == .waiting || stage == .yourTurn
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

    /// At most this many characters of ask text show, after the line cut.
    static let maxText = 300

    /// `text` cut to `maxText` characters, the last one an ellipsis when it was cut.
    static func capped(_ text: String, max: Int = maxText) -> String {
        text.count > max ? String(text.prefix(max - 1)) + "…" : text
    }

    /// What one pass of a follow loop came to.
    enum Outcome: Equatable {
        /// The card was read. `changed` is true when its status changed.
        case read(changed: Bool)
        /// The read failed.
        case failed
        /// A read timed out. A timeout drops the shared login, so the loop stops at once rather
        /// than drop it again on every pass.
        case timedOut
    }

    /// When a follow loop reads next, or that it stops. A good read waits 3 seconds. A failed read
    /// backs off, 6 then 12 seconds, and the third failed read in a row stops the loop, as the
    /// chat's reply poll does. A loop also stops after 30 minutes with no change of status. A
    /// stopped loop starts again when the view appears, the card changes or the app becomes active.
    struct Schedule: Equatable {
        static let base: TimeInterval = 3
        static let maxMisses = 3
        static let maxQuiet: TimeInterval = 30 * 60

        private(set) var misses = 0
        private(set) var quietSince: Date

        init(now: Date) { quietSince = now }

        /// The wait before the next read, or nil when the loop stops.
        mutating func next(after outcome: Outcome, now: Date) -> TimeInterval? {
            switch outcome {
            case .timedOut:
                return nil
            case .failed:
                misses += 1
                guard misses < Self.maxMisses else { return nil }
                return Self.base * pow(2, Double(misses))
            case .read(let changed):
                misses = 0
                if changed { quietSince = now }
                return now.timeIntervalSince(quietSince) >= Self.maxQuiet ? nil : Self.base
            }
        }
    }

    /// Runs one follow loop: `pass` reads, `schedule` decides the wait, until it stops or the
    /// task is cancelled.
    @MainActor
    static func loop(_ pass: @MainActor () async -> Outcome) async {
        var schedule = Schedule(now: .now)
        while !Task.isCancelled {
            guard let wait = schedule.next(after: await pass(), now: .now) else { return }
            try? await Task.sleep(for: .seconds(wait))
        }
    }

    /// The outcome of a read that threw.
    static func outcome(of error: Error) -> Outcome {
        error is TimedOut ? .timedOut : .failed
    }
}

/// One follow loop per job (item 122): the job sheet owns the loop of its job while it is up, and
/// the card of that job pauses its own loop until the sheet closes.
@MainActor
@Observable
final class JobFollowers {
    static let shared = JobFollowers()

    /// The jobs whose sheet is up.
    private(set) var sheets: Set<Int> = []

    func sheetOpened(_ id: Int) { sheets.insert(id) }
    func sheetClosed(_ id: Int) { sheets.remove(id) }
    /// False while the sheet of the same job follows it.
    func cardFollows(_ id: Int) -> Bool { !sheets.contains(id) }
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

    /// One line for the card: the command when there is one, else the question. At most 300 characters.
    var summary: String {
        if let command { return JobFollow.capped("run \(command)?") }
        return JobFollow.capped(question ?? lines.last ?? "")
    }

    /// The whole ask for the sheet, one line each. At most 300 characters.
    var text: String { JobFollow.capped(lines.joined(separator: "\n")) }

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


/// Display text only. This parser cannot mark a terminal safe for input.
struct TaskQuestion: Equatable {
    var title: String
    var options: [String] = []
    var setup = false
    var permission = false

    static func read(_ capture: String) -> Self? {
        let lines = JobReply.lines(of: capture).plain
        let setup = ClaudeSetup.visible(lines)
        if !setup, let ask = JobAsk(screen: lines.joined(separator: "\n")) {
            return Self(title: ask.question ?? "Review the request", permission: true)
        }
        var rows = lines.map { $0.trimmingCharacters(in: .whitespaces) }
        if setup, let start = rows.lastIndex(of: ClaudeSetup.title) { rows.removeSubrange(start...) }
        if let end = rows.lastIndex(where: { $0.hasPrefix("❯") }) {
            rows.removeSubrange(end...)
        }
        while let line = rows.last, line.isEmpty || line.allSatisfy({ $0 == "─" })
            || ("·✢✳✶✻✽∗*".contains(line.prefix(1)) && line.contains(" for ")) {
            rows.removeLast()
        }
        let fallback: Self? = setup ? Self(title: "Review Claude Code setup", setup: true) : nil
        if let turn = rows.lastIndex(where: { $0.hasPrefix("⏺ ") || $0.hasPrefix("❯") }) {
            guard rows[turn].hasPrefix("⏺ ") else { return fallback }
            rows.removeFirst(turn)
            rows[0] = String(rows[0].dropFirst(2))
        }
        let first = rows.lastIndex { $0.hasPrefix("1. ") || $0.hasPrefix("1) ") }
        let end = first ?? rows.count
        guard let q = rows[..<end].lastIndex(where: { !$0.isEmpty }), rows[q].hasSuffix("?"),
              rows[q].count <= 300 else { return fallback }
        var options: [String] = []
        for line in rows[end...] where !line.isEmpty {
            let n = options.count + 1
            if line.hasPrefix("\(n). ") || line.hasPrefix("\(n)) ") {
                options.append(String(line.dropFirst(3)))
            } else if !options.isEmpty {
                options[options.count - 1] += " " + line
            }
        }
        guard first == nil || (2...9).contains(options.count) else { return fallback }
        return Self(title: rows[q], options: options, setup: setup)
    }

    #if DEBUG && targetEnvironment(simulator)
    static func sample(_ id: Int) -> Self? {
        guard id == 46, SampleFlag.on("-KessikPreviewQuestions") else { return nil }
        return Self(title: "Which changes should I include?",
                    options: ["Only public changes", "All merged changes", "Choose a different range"], setup: true)
    }
    #endif
}
