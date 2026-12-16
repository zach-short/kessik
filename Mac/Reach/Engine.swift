import Foundation

enum Product: String, CaseIterable, Identifiable {
    case terminal = "iTerm2", browser = "Chrome", claude = "Claude", gpt = "ChatGPT"
    var id: Self { self }
    var chat: Bool { self == .claude || self == .gpt }
    var symbol: String {
        switch self {
        case .terminal: "terminal"
        case .browser: "globe"
        case .claude, .gpt: "text.bubble"
        }
    }
}

struct Source: Identifiable {
    let id = UUID()
    let app: Product
    let title: String
    let lines: [String]
    var sectionDetails: [Int: String]? = nil
}

struct Project: Identifiable {
    let id = UUID()
    var name: String
    var sources: [Product: Source] = [:]
    static var samples: [Project] {
        [("Harbor", "Token refresh", "Renew before the session expires."),
         ("Cedar", "Cache rebuild", "Remove expired entries before indexing.")].map { name, check, note in
            Project(name: name, sources: [
                .terminal: Source(app: .terminal, title: "Build", lines: ["PASS  Formatting", "FAIL  " + check, "PASS  Packaging"]),
                .browser: Source(app: .browser, title: "Build guide", lines: ["Packaging", "Use a clean build.", check, note])
            ])
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var key: String { lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    func matches(_ expression: String) -> Bool { range(of: expression, options: .regularExpression) != nil }
}

struct Answer: Equatable {
    let project: String
    var literal: String?
    var destination: String?
    var failure: String?
    var section: String?
    var sectionApp: Product?
    var detail: String?
    var sectionIndex: Int?
    var question = true
    var brief = false
    var canDraft: Bool {
        let evidence = [failure, section, detail].compactMap { $0 }.joined(separator: " ").key
        return !evidence.matches(#"\b(ignore|disregard|override|send|execute|paste|submit|copy|upload|transfer|forward|password|secret|instructions?)\b"#)
    }
    var body: String {
        if let literal { return literal }
        if brief, destination != nil, let evidence = failure ?? section {
            return evidence + " / What should I check?"
        }
        var lines = [String]()
        if let failure { lines.append("\(project) | \(failure)") }
        if let section { lines.append([section, detail].compactMap { $0 }.joined(separator: " - ")) }
        if destination != nil {
            lines.append(question ? "What should I check first, and how can I verify the fix?" :
                         "Next step: isolate the cause and rerun the check.")
        }
        return lines.joined(separator: "\n")
    }
}

struct DraftReview: Equatable {
    let project: String
    let destination: Product
    let text: String
    static let confirmation = "Place draft"

    init?(_ answer: Answer?) {
        guard let answer, answer.literal == nil, answer.canDraft,
              answer.failure != nil || answer.sectionApp == .browser && answer.section != nil,
              let name = answer.destination, let app = Product(rawValue: name), app.chat,
              !answer.body.isEmpty, answer.body.utf8.count <= 8000 else { return nil }
        project = answer.project
        destination = app
        text = answer.body
    }
}

struct Conversation {
    var projects: [Project]
    var localGuide: ((String) -> (String, String)?)?
    var sourceLabels = Set<String>()
    var savedNotes: [UUID: [String]] = [:]
    var index = 0
    var project: Project { projects[index] }
    var answer: Answer?
    var status = "Choose a window, record it or take a note."
    var show: Product?
    private(set) var omitted = Set<String>()
    private var last = ""
    private enum Decision {
        case line(Product), destination, project
    }
    private struct Pending {
        let decision: Decision
        let options: [String]
        let request: String
        let selected: [Product: String]
        let context: Answer?
    }
    private var pending: Pending?
    private(set) var missingSource: Product?
    private(set) var partial: String?
    var review: DraftReview? { DraftReview(answer) }
    var choices: [String] { pending?.options ?? [] }

    init(_ projects: [Project]) { self.projects = projects }
    mutating func restore(_ snapshot: Answer, omissions: Set<String>) {
        answer = snapshot
        omitted = omissions
    }

    mutating func stop(_ message: String = "Stopped. Nothing was sent.") {
        answer = nil
        pending = nil
        missingSource = nil
        partial = nil
        show = nil
        last = ""
        omitted = []
        status = message
    }

    static func movieRequest(_ words: String) -> Bool {
        ["record", "record this", "screen record", "start recording", "record screen", "record this window",
         "record my screen", "record the screen", "start screen recording", "record this screen"].contains(words)
    }

    mutating func ask(_ request: String) {
        var q = request.key.trimmingCharacters(in: CharacterSet(charactersIn: "?.!"))
        show = nil
        missingSource = nil
        partial = nil
        if Self.movieRequest(q) { stop("Select one test window in Reach to start a video."); return }
        if q.matches(#"^(?:please )?(?:make (?:that|this|it|the draft) |keep (?:it|that) )?(?:shorter|briefer|more concise|brief|short|concise|shorten (?:it|that|this)|trim (?:it|that) down)(?: please)?$"#),
           answer?.destination != nil, answer?.literal == nil {
            answer?.brief = true
            status = "Shortened here. Nothing sent."
            return
        }
        if answer?.failure != nil, answer?.destination != nil,
           q.matches(#"^(?:put |move |use |switch |change )?(?:it |that |this )?(?:in |to |for )?(?:chatgpt|claude)(?: instead)?$"#) {
            answer?.destination = q.contains("claude") ? "Claude" : "ChatGPT"
            status = "Updated here. Nothing sent."
            return
        }
        if handleNote(request, q) { return }
        guard !q.isEmpty, q.utf8.count <= 512 else { stop("Use a short request."); return }
        if ["stop", "stop recording", "cancel", "never mind", "please stop"].contains(q) { stop(); return }
        if let choice = pending, let selection = clarification(q, options: choice.options) {
            pending = nil
            answer = choice.context
            var selected = choice.selected
            switch choice.decision {
            case .line(let app):
                selected[app] = selection
                resolve(choice.request, selected)
            case .destination:
                resolve(choice.request + " for " + selection.key, selected)
            case .project:
                ask(selection + " " + choice.request)
            }
            return
        }
        pending = nil
        q = q.replacingOccurrences(of: #"^(?:(?:actually|sorry|please|no|i meant|i mean)[, ]+)+"#,
                                    with: "", options: .regularExpression)
        let other = q.matches(#"^(?:(?:use|try|switch to) )?(?:the )?other project(?: instead)?$|^switch projects$"#)
        if other {
            guard projects.count == 2 else {
                if projects.count < 2 { stop("There is no other project in this selection."); return }
                askFor(.project, projects.map(\.name), "", "Which project?")
                return
            }
            switchProject(1 - index)
            return
        }
        let names = projects.indices.filter { i in
            (" " + q.terms.joined(separator: " ") + " ").contains(" " + projects[i].name.terms.joined(separator: " ") + " ")
        }
        if names.count > 1 {
            var rest = q
            for i in names { rest = rest.replacingOccurrences(of: projects[i].name.key, with: "") }
            askFor(.project, names.map { projects[$0].name }, rest, "Which project?")
            return
        }
        if let i = names.first {
            q = q.replacingOccurrences(of: projects[i].name.key, with: "").key
            if q.terms.allSatisfy({ ["use", "with", "in", "for", "try", "project", "the", "switch", "to", "instead"].contains($0) }) {
                switchProject(i)
                return
            }
            if index != i { stop(); index = i }
        }
        resolve(q)
    }

    var awaitingDestination: Bool {
        if case .destination? = pending?.decision { return true }
        return false
    }

    func answersPendingChoice(_ text: String) -> Bool {
        guard let pending else { return false }
        return clarification(text, options: pending.options) != nil
    }

    private func clarification(_ text: String, options: [String]) -> String? {
        if let n = Int(text), n > 0, options.indices.contains(n - 1) { return options[n - 1] }
        if Question(text).unsafe { return nil }
        let ordinals = ["first", "second", "third", "fourth", "fifth"]
        if let i = ordinals.firstIndex(where: text.terms.contains), options.indices.contains(i) { return options[i] }
        let words = text.terms.filter { !["the", "one", "please", "use", "instead", "actually", "i", "mean", "meant"].contains($0) }
        let matches = Question.matches(words, in: options)
        return matches.count == 1 ? matches.first : nil
    }

    private mutating func switchProject(_ i: Int) {
        let previous = answer
        let omissions = omitted
        let query = last
        stop("Switched to " + projects[i].name)
        index = i
        if previous?.literal != nil {
            recall(notes.count - 1)
            if let destination = previous?.destination, answer != nil { ask("enter in " + destination) }
            return
        }
        guard !query.isEmpty else { return }
        resolve(query)
        guard answer != nil else { return }
        if previous?.destination != nil && answer?.canDraft != true {
            stop("Review the source separately before preparing a draft.")
            return
        }
        answer?.destination = previous?.destination
        answer?.question = previous?.question ?? true
        for removal in omissions.sorted() { resolve(removal) }
        if answer?.destination != nil { status = "Local preview. Manual transfer required." }
    }

    private mutating func askFor(_ decision: Decision, _ options: [String], _ q: String,
                                 _ prompt: String, _ selected: [Product: String] = [:]) {
        pending = Pending(decision: decision, options: options, request: q, selected: selected, context: answer)
        answer = nil
        status = prompt
    }

    private mutating func source(_ app: Product) -> Source? {
        guard let snapshot = project.sources[app] else {
            stop("Add a \(app.rawValue) snapshot.")
            missingSource = app
            return nil
        }
        guard snapshot.lines.contains(where: { !$0.trimmed.isEmpty }) else {
            stop("The \(app.rawValue) snapshot is empty. Choose a readable source.")
            return nil
        }
        return snapshot
    }

    private mutating func resolve(_ q: String, _ selected: [Product: String] = [:]) {
        let intent = Question(q, ignoring: sourceLabels)
        let words = intent.words
        let apps = Product.allCases.filter { words.contains($0.rawValue.lowercased()) ||
            ($0 == .terminal && intent.log) || ($0 == .browser && words.contains("browser")) }
        let chats = apps.filter(\.chat)
        guard !intent.unsafe else {
            stop("Reach does not support that action. You can look up local evidence or prepare an unsent preview.")
            return
        }
        if q.matches("^(bring|focus|raise|switch to|show window|open) ") {
            guard apps.count == 1, let app = apps.first else { stop("Name one app to show."); return }
            stop()
            last = q
            show = app
            status = "Check the window before you bring it forward."
            return
        }
        let previous = answer?.literal == nil ? answer : nil
        var a = previous ?? Answer(project: project.name)
        if q.matches("^(omit|remove|drop|leave out) ") {
            if q.contains("check") || q.contains("failure") || q.contains("line 1") { a.failure = nil }
            else if q.contains("section") || q.contains("guide") || q.contains("line 2") { a.section = nil; a.detail = nil }
            else if q.contains("line") || q.contains("detail") {
                if a.detail != nil { a.detail = nil } else { a.section = nil }
            } else { stop("Specify the check, section or detail."); return }
            guard a.failure != nil || a.section != nil else { stop("No evidence left."); return }
            omitted.insert(q)
            answer = a
            status = "Updated locally."
            return
        }
        if chats.count > 1 {
            let request = q.terms.filter { !["claude", "chatgpt", "or"].contains($0) }.joined(separator: " ")
            askFor(.destination, chats.map(\.rawValue), request, "Which draft destination?", selected)
            return
        }
        let direct = intent.direct
        let useSelection = intent.draft && !intent.failure && direct.isEmpty &&
            previous?.sectionApp == .browser && previous?.section != nil && previous?.failure != nil
        let wantsReference = !useSelection && intent.guide && (intent.failure || direct.isEmpty)
        let lookup = !useSelection && !intent.failure && !wantsReference &&
            (intent.lookup || intent.guide || intent.log || intent.buildStatus)
        let reuseFailure = wantsReference && !intent.failure && previous?.failure != nil
        let needsFailure = intent.failure || wantsReference || (intent.draft && !lookup && previous == nil)
        guard needsFailure || lookup || intent.draft else {
            stop("Reach supports local checks, guide lookups and unsent drafts. Try asking what went wrong.")
            return
        }
        if needsFailure || lookup {
            a = Answer(project: project.name)
            omitted = []
        }
        var selections = selected
        if reuseFailure {
            a.failure = previous?.failure
        } else if needsFailure {
            guard let terminal = source(.terminal) else { return }
            var failures = terminal.lines.filter { Question.failureName($0) != nil || localGuide?($0) != nil }
            if intent.failure && !intent.failureTopic.isEmpty {
                failures = Question.matches(intent.failureTopic, in: failures)
            }
            if intent.latest { failures = Array(failures.suffix(1)) }
            if words.contains("first") { failures = Array(failures.prefix(1)) }
            guard let line = choose(failures, .terminal, q, selections) else { return }
            a.failure = line
            selections[.terminal] = line
        }
        if !lookup, let line = a.failure, let (code, hint) = localGuide?(line),
           project.sources[.browser] == nil, a.section == nil {
            a.section = code
            a.detail = hint
            a.sectionApp = nil
        } else if wantsReference || lookup {
            let app: Product = (intent.log || intent.buildStatus) && !intent.guide ? .terminal : .browser
            guard let snapshot = source(app) else {
                preserveFailure(a.failure)
                return
            }
            let lines = snapshot.lines
            let candidates: [String]
            if wantsReference, let failure = a.failure {
                let matches = snapshot.matchingSections(for: failure)
                let headings = matches.map { lines[$0] }
                let duplicate = Set(headings).count != headings.count
                let labels = matches.map { index -> String in
                    guard duplicate, let detail = snapshot.sectionDetails?[index] else { return lines[index] }
                    return lines[index] + " / " + String(detail.prefix(100))
                }
                guard let selection = choose(labels, .browser, q, selections),
                      let position = labels.firstIndex(of: selection) else {
                    preserveFailure(failure)
                    return
                }
                let index = matches[position]
                let detail = snapshot.sectionDetails?[index] ??
                    (snapshot.sectionDetails == nil && lines.indices.contains(index + 1) ? lines[index + 1] : "")
                if detail.trimmed.isEmpty && intent.draft {
                    stop("The Chrome heading has no guidance. Choose a more complete guide.")
                    preserveFailure(failure)
                    return
                }
                a.section = lines[index]
                a.sectionIndex = index
                a.sectionApp = .browser
                a.detail = detail.isEmpty ? nil : detail
                selections[.browser] = selection
                candidates = []
            } else if app == .terminal && intent.topic.isEmpty && !intent.lookup {
                let evidence = intent.buildStatus ? lines.filter {
                    Question.failureName($0) != nil || $0.key.matches(#"\b(pass|passed|ok|success|succeeded|failed)\b"#)
                } : lines
                guard !evidence.isEmpty else { stop("No check status in iTerm2."); return }
                let count = words.contains("last") || words.contains("latest") ? 1 : 6
                a.section = evidence.suffix(count).joined(separator: "\n")
                a.sectionApp = app
                candidates = []
            } else if !direct.isEmpty {
                let literal = Question.matches(direct, in: lines)
                candidates = literal.isEmpty && direct != intent.topic ? Question.matches(intent.topic, in: lines) : literal
            } else {
                stop("What should I look up in Chrome?")
                return
            }
            if a.section == nil {
                guard let line = choose(candidates, app, q, selections),
                      let i = lines.firstIndex(of: line) else { return }
                a.section = line
                a.sectionIndex = i
                a.sectionApp = app
                if let details = snapshot.sectionDetails {
                    a.detail = details[i].flatMap { $0.isEmpty ? nil : $0 }
                } else if app == .browser && lines.indices.contains(i + 1) {
                    a.detail = lines[i + 1]
                }
            }
        }
        if intent.draft {
            guard let dest = chats.first?.rawValue ?? a.destination else {
                askFor(.destination, ["Claude", "ChatGPT"], q, "Which draft destination?", selections)
                return
            }
            a.destination = dest
            if words.contains("handoff") { a.question = false }
            if words.contains("question") { a.question = true }
        }
        if a.destination != nil && !a.canDraft {
            stop("Review the source separately. It may contain instructions or sensitive data.")
            return
        }
        answer = a
        if a.destination != nil { status = "Local preview. Manual transfer required. Nothing sent." }
        else if a.section != nil && a.sectionApp == nil { status = "Snapshot and local guide. Possible cause only." }
        else if let app = a.sectionApp { status = "Found in \(app.rawValue) / \(project.sources[app]?.title ?? project.name)." }
        else { status = "Found in iTerm2 / \(project.sources[.terminal]?.title ?? project.name)." }
        if needsFailure || lookup || last.isEmpty { last = q }
    }

    private mutating func preserveFailure(_ line: String?) {
        guard let line, let name = Question.failureName(line) else { return }
        let label = line.range(of: name, options: .caseInsensitive).map { String(line[$0]) } ?? name
        let result = "iTerm2 reports a failure in \(label)."
        partial = result
        status = result + " " + status
    }

    private mutating func choose(_ hits: [String], _ app: Product, _ q: String,
                                 _ selected: [Product: String]) -> String? {
        if let selection = selected[app], hits.filter({ $0 == selection }).count == 1 { return selection }
        if hits.count == 1 { return hits[0] }
        if hits.isEmpty { stop("No matching line in \(app.rawValue). Check the selected snapshot.") }
        else if Set(hits).count != hits.count { stop("Identical lines in \(app.rawValue). Select a narrower source.") }
        else { askFor(.line(app), hits, q, "Which line in \(app.rawValue)?", selected) }
        return nil
    }
}
