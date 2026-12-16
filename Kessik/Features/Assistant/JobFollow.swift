import Foundation
import Observation

/// The original task cards determine which jobs the open chat can follow.
/// One jobs read serves every matching card. Sample at most one working pane per read.
struct ChatTaskWatch: Equatable {
    let instance: UUID
    let account: AssistantListAccount
    let cards: [Assistant.Card]

    init?(instance: UUID, account: AssistantListAccount, messages: [Assistant.Message]) {
        var seen = Set<Int>()
        cards = messages.reversed().compactMap(\.card).filter {
            $0.archivedAt == nil && JobFollow.follows(status: $0.status) && seen.insert($0.id).inserted
        }
        guard !cards.isEmpty else { return nil }
        self.instance = instance
        self.account = account
    }

    static func matches(_ job: Assistant.Job, _ card: Assistant.Card) -> Bool {
        job.id == card.id && job.repo == card.repo && job.path == card.path && job.task == card.task &&
            job.session == "job-\(job.id)"
    }

    /// A pull to refresh and a badge read can finish in either order.
    static func latest(_ incoming: [Assistant.Job], after previous: [Assistant.Job]) -> [Assistant.Job] {
        incoming.map { job in
            guard let prior = previous.first(where: { $0.id == job.id }), prior != job,
                  prior.session == job.session, prior.repo == job.repo, prior.path == job.path,
                  prior.task == job.task, prior.archivedAt == job.archivedAt else { return job }
            if prior.status == "finished" && job.status != "finished" { return prior }
            if let old = TaskItem.parse(prior.updatedAt), let new = TaskItem.parse(job.updatedAt), new < old {
                return prior
            }
            return job
        }
    }

    struct Update: Equatable {
        let watch: ChatTaskWatch
        let jobs: [Assistant.Job]
        let attempt: Int
        var failed = false

        var missing: Bool {
            watch.cards.contains { card in !jobs.contains { matches($0, card) } }
        }

        var active: [Assistant.Job] {
            watch.cards.compactMap { card in
                jobs.first { matches($0, card) && $0.archivedAt == nil && JobFollow.follows(status: $0.status) }
            }
        }

        var delay: Int? {
            let live = active
            guard !failed, !live.isEmpty else { return nil }
            return live.contains { $0.status != "waiting" } ? 6 : 15
        }

        var worker: Assistant.Job? { nextWorker(reports: [:]) }

        func nextWorker(reports: [Int: Report]) -> Assistant.Job? {
            guard !failed else { return nil }
            let working = active.filter { $0.status == "started" }
            let stopped = active.filter { endedTurn($0) }.prefix(6).filter { reports[$0.id]?.job != $0 }
            // Give a fresh result the first read. Keep live jobs moving even when a result is missing.
            if !stopped.isEmpty, working.isEmpty || attempt.isMultiple(of: 2) {
                return stopped[(working.isEmpty ? attempt : attempt / 2) % stopped.count]
            }
            guard !working.isEmpty else { return nil }
            return working[(stopped.isEmpty ? attempt : attempt / 2) % working.count]
        }
    }

    static func endedTurn(_ job: Assistant.Job) -> Bool {
        job.status == "waiting" && job.lastEvent == "stop"
    }

    /// A narrow terminal can scroll the first bullet off the screen. Read only the
    /// explicitly labelled final paragraph of the latest turn. Never treat it as proof.
    static func finalReport(_ pane: String) -> String? {
        let lines = JobReply.lines(of: pane).plain.suffix(120)
        var parts = [String]()
        var finished = false
        for line in lines {
            if line.hasPrefix("❯") || line.hasPrefix("⏺ ") {
                if line.hasPrefix("❯"), line.dropFirst().trimmingCharacters(in: .whitespaces).isEmpty { continue }
                parts = []
                finished = false
            }
            guard !finished else { continue }
            if line.hasPrefix("⏺ ") || line.hasPrefix("  ") {
                let text = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
                if text.hasPrefix("Result: ") || text.hasPrefix("Blocked: ") {
                    parts = [text]
                } else if !parts.isEmpty, !text.isEmpty {
                    parts.append(text)
                }
            } else if !parts.isEmpty {
                finished = true
            }
        }
        guard !parts.isEmpty else { return nil }
        let report = parts.joined(separator: " ")
        guard !report.unicodeScalars.contains(where: { JobReply.refusedCategories.contains($0.properties.generalCategory) }) else { return nil }
        return JobFollow.capped(report)
    }

    struct Report: Equatable {
        let job: Assistant.Job
        let text: String

        init?(job: Assistant.Job, pane: String) {
            guard job.archivedAt == nil, job.session == "job-\(job.id)" else { return nil }
            let summary = endedTurn(job) ? finalReport(pane) : nil
            guard let line = summary ?? (job.status == "started" ? WorkerUpdate.reports(pane).last : nil),
                  !line.unicodeScalars.contains(where: { JobReply.refusedCategories.contains($0.properties.generalCategory) })
            else { return nil }
            self.job = job
            text = line
        }
    }

    /// Pin the capture to a single pane in the expected project. No terminal input.
    static func command(_ job: Assistant.Job) -> String? {
        guard job.id > 0, job.session == "job-\(job.id)", job.status == "started" || endedTurn(job), job.archivedAt == nil,
              job.path.hasPrefix("/"), !job.path.contains("\n"), !job.path.contains("\0") else { return nil }
        let target = Tmux.quote("=" + job.session + ":")
        return Tmux.pathPrefix + "pane=$(tmux list-panes -s -t " + target + " -F '#{pane_id}' 2>/dev/null); "
            + "case \"$pane\" in %*) ;; *) exit 0 ;; esac; case \"${pane#%}\" in ''|*[!0-9]*) exit 0 ;; esac; "
            + "[ \"$(tmux display-message -p -t \"$pane\" '#{session_name}' 2>/dev/null)\" = " + Tmux.quote(job.session) + " ] && "
            + "[ \"$(tmux display-message -p -t \"$pane\" '#{session_path}' 2>/dev/null)\" = " + Tmux.quote(job.path) + " ] && "
            + "tmux capture-pane -p -J -t \"$pane\" 2>/dev/null; true"
    }
}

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

    /// The lines the worker printed (its messages and tool output), without the spinner, the
    /// input box or the footer. A change between two reads is progress (item 162); a spinner that
    /// only counts seconds is not.
    static func printed(_ capture: String) -> [String] {
        Array(JobReply.lines(of: capture).plain.compactMap { row in
            let line = row.trimmingCharacters(in: .whitespaces)
            return line.hasPrefix("⏺") || line.hasPrefix("⎿") ? line : nil
        }.suffix(60))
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

/// What the worker's screen shows about its work (item 177): the checks its commands ran and the
/// files its edits changed, read from the tool output under each `⏺` call. The worker's own words
/// never count, so a final line such as "All tests pass" adds nothing here. Only the visible screen
/// is read: a check that scrolled away is not seen, and the lines say "on screen" for that reason.
struct WorkEvidence: Equatable {
    enum Outcome: String, Equatable { case passed, failed, skipped, unknown }
    enum Step: Equatable {
        case check(String, Outcome)
        case edit(String, applied: Bool)
    }

    /// One check: its last run, and whether an applied edit came after that run.
    struct Check: Equatable {
        var command: String
        var outcome: Outcome
        var stale: Bool
    }

    var steps: [Step]

    init(steps: [Step]) { self.steps = steps }

    /// A command is a check when it tests, builds, lints or verifies.
    static func isCheck(_ command: String) -> Bool {
        command.range(of: #"(?i)\b(test|tests|check|lint|build|verify|pytest|jest|vitest|tsc|typecheck|xcodebuild|mypy|ruff|swiftlint|clippy)\b"#,
                      options: .regularExpression) != nil
    }

    /// The outcome a check's printed output shows. A failure wins over a skip, a skip over a pass;
    /// output with none of these, or cut off, is unknown.
    static func outcome(_ output: String) -> Outcome {
        var text = output
        for zero in [#"(?i)\b0 (failed|failures?|errors?)\b"#, #"(?i)\bwith 0 failures\b"#] {
            text = text.replacingOccurrences(of: zero, with: "", options: .regularExpression)
        }
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has(#"(?i)error: exit code [1-9]|\b[1-9][0-9]* (failed|failures?|errors?)\b|\bfail(ed|ure|s)?\b|\bFAIL\b|\berror:|traceback"#) {
            return .failed
        }
        if has(#"(?i)user rejected|\binterrupted\b|no tests (found|ran|to run|were run)|\bexecuted 0 tests\b|(^|[^0-9])0 tests\b|\bskipp(ed|ing)\b|\bnot run\b"#) {
            return .skipped
        }
        if has(#"(?i)\bpass(ed|es|ing)?\b|\bsucceeded\b|\bok\b|✓|✔|with 0 failures|\bbuild complete\b"#)
            || output.range(of: #"(?i)with 0 failures"#, options: .regularExpression) != nil {
            return .passed
        }
        return .unknown
    }

    /// Reads the tool calls on a screen. Only `Bash` calls that check and file edits count.
    static func read(_ capture: String) -> WorkEvidence {
        let lines = JobReply.lines(of: capture).plain.suffix(200)
        var steps: [Step] = []
        var call: (tool: String, argument: String)?
        var output: [String] = []
        func close() {
            guard let current = call else { return }
            let text = output.joined(separator: "\n")
            switch current.tool {
            case "Bash" where isCheck(current.argument):
                steps.append(.check(current.argument, outcome(text)))
            case "Update", "Edit", "Write", "MultiEdit":
                let failed = text.range(of: #"(?i)^\s*(error|user rejected|interrupted)|string to replace not found|error editing file"#,
                                        options: .regularExpression) != nil
                steps.append(.edit(current.argument, applied: !failed))
            default:
                break
            }
            call = nil
            output = []
        }
        for raw in lines {
            if raw.hasPrefix("⏺ ") || raw.hasPrefix("❯") || (!raw.isEmpty && !raw.hasPrefix(" ")) {
                close()
                let text = String(raw.dropFirst(2))
                if raw.hasPrefix("⏺ "), let open = text.firstIndex(of: "("), text.hasSuffix(")") {
                    let tool = String(text[..<open])
                    if tool.allSatisfy({ $0.isLetter }) {
                        call = (tool, String(text[text.index(after: open)..<text.index(before: text.endIndex)]))
                    }
                }
                continue
            }
            guard call != nil else { continue }
            let line = raw.trimmingCharacters(in: .whitespaces)
            output.append(line.hasPrefix("⎿") ? String(line.dropFirst()).trimmingCharacters(in: .whitespaces) : line)
        }
        close()
        return WorkEvidence(steps: steps)
    }

    /// The last run of each check, in the order of those runs.
    var checks: [Check] {
        var result: [Check] = []
        for (index, step) in steps.enumerated() {
            guard case .check(let command, let outcome) = step else { continue }
            let stale = steps[(index + 1)...].contains { if case .edit(_, true) = $0 { return true } else { return false } }
            result.removeAll { $0.command == command }
            result.append(Check(command: command, outcome: outcome, stale: stale))
        }
        return result
    }

    /// Files whose last edit applied.
    var changed: [String] { files(applied: true) }
    /// Files whose last edit did not apply.
    var notApplied: [String] { files(applied: false) }

    private func files(applied wanted: Bool) -> [String] {
        var last: [(String, Bool)] = []
        for case .edit(let file, let applied) in steps {
            last.removeAll { $0.0 == file }
            last.append((file, applied))
        }
        return last.filter { $0.1 == wanted }.map(\.0)
    }

    /// True when a check failed after another check had passed.
    var failedAfterPass: Bool {
        var passed = false
        for case .check(_, let outcome) in steps {
            if outcome == .passed { passed = true }
            if outcome == .failed, passed { return true }
        }
        return false
    }

    /// What blocks the result, most serious first, or nil when every check on screen passed after the
    /// last change.
    enum Gap: Equatable { case failed, notApplied, skipped, stale, unknown, noCheck }

    var gap: Gap? {
        let checks = checks
        if checks.contains(where: { $0.outcome == .failed }) { return .failed }
        if !notApplied.isEmpty { return .notApplied }
        if checks.contains(where: { $0.outcome == .skipped }) { return .skipped }
        if checks.contains(where: { $0.stale }) { return .stale }
        if checks.contains(where: { $0.outcome == .unknown }) { return .unknown }
        if checks.isEmpty { return .noCheck }
        return nil
    }

    /// The lines under the headline: which checks ran and how, and what changed.
    var lines: [String] {
        var lines: [String] = []
        let checks = checks
        if checks.isEmpty {
            lines.append("No check ran on the worker's screen.")
        } else {
            let each = checks.map { check -> String in
                let word: String = switch check.outcome {
                case .passed: "passed"
                case .failed: "failed"
                case .skipped: "skipped or ran no tests"
                case .unknown: "result not shown"
                }
                return JobFollow.capped(check.command, max: 60) + " " + word + (check.stale ? ", before the last change" : "")
            }
            lines.append("Checks on screen: " + each.joined(separator: "; ") + ".")
        }
        let changed = changed, missing = notApplied
        if !changed.isEmpty || !missing.isEmpty {
            var parts: [String] = []
            if !changed.isEmpty { parts.append("Changed: " + changed.joined(separator: ", ") + ".") }
            if !missing.isEmpty { parts.append("Did not apply: " + missing.joined(separator: ", ") + ".") }
            lines.append(parts.joined(separator: " "))
        } else if checks.isEmpty {
            lines[0] = "No check or change on the worker's screen."
        }
        return lines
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
