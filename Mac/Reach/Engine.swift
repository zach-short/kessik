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
    var question = true
    var canDraft: Bool {
        let evidence = [failure, section, detail].compactMap { $0 }.joined(separator: " ").key
        return !evidence.matches(#"\b(ignore|disregard|override|send|execute|paste|submit|password|secret|instructions?)\b"#)
    }
    var body: String {
        if let literal { return literal }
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

struct Conversation {
    var projects: [Project]
    var savedNotes: [UUID: [String]] = [:]
    var index = 0
    var project: Project { projects[index] }
    var answer: Answer?
    var status = "Choose a window, record it or take a note."
    var show: Product?
    private var omitted = Set<String>()
    private var last = ""
    private var pending: (Product, [String], String)?
    var choices: [String] { pending?.1 ?? [] }

    init(_ projects: [Project]) { self.projects = projects }
    mutating func stop(_ message: String = "Stopped. Nothing was sent.") {
        answer = nil
        pending = nil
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
        if Self.movieRequest(q) { stop("Select one test window in Reach to start a video."); return }
        if handleNote(request, q) { return }
        guard !q.isEmpty, q.utf8.count <= 512 else { stop("Use a short request."); return }
        if ["stop", "stop recording", "cancel", "never mind"].contains(q) { stop(); return }
        if let pending, let n = Int(q), pending.1.indices.contains(n - 1) {
            self.pending = nil
            resolve(pending.2, selection: (pending.0, pending.1[n - 1]))
            return
        }
        pending = nil
        if ["other project", "the other project", "switch projects"].contains(q) {
            guard projects.count == 2 else { stop("Choose a project by name."); return }
            index = 1 - index
            let previous = answer
            let omissions = omitted
            answer = nil
            if previous?.literal != nil {
                recall(notes.count - 1)
                if let destination = previous?.destination, answer != nil { ask("enter in " + destination) }
                return
            }
            guard !last.isEmpty else { stop("Switched to " + project.name); return }
            resolve(last)
            guard answer != nil else { return }
            if previous?.destination != nil && answer?.canDraft != true {
                stop("Review the source separately before preparing a draft.")
                return
            }
            answer?.destination = previous?.destination
            answer?.question = previous?.question ?? true
            for removal in omissions.sorted() { resolve(removal) }
            if answer?.destination != nil { status = "Local draft. Nothing sent." }
            return
        } else {
            let names = projects.indices.filter { i in
                (" " + q + " ").contains(" " + projects[i].name.key + " ")
            }
            guard names.count < 2 else { stop("Name one project."); return }
            if let i = names.first {
                if index != i { answer = nil; last = "" }
                index = i
                q = (" " + q + " ").replacingOccurrences(of: " " + project.name.key + " ", with: " ").trimmed
                if q.isEmpty { stop("Switched to " + project.name); return }
            }
        }
        resolve(q)
    }

    private mutating func resolve(_ q: String, selection: (Product, String)? = nil) {
        let words = Set(q.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        let apps = Product.allCases.filter { words.contains($0.rawValue.lowercased()) ||
            ($0 == .terminal && !words.isDisjoint(with: ["terminal", "iterm"])) }
        let chats = apps.filter(\.chat)
        guard chats.count < 2, words.isDisjoint(with: ["send","submit","post","paste","run","delete","execute","type","stop","cancel","not","never"]) else {
            stop("Use one destination. Reach only reads snapshots and prepares local drafts.")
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
        var a = answer?.literal == nil ? (answer ?? Answer(project: project.name)) : Answer(project: project.name)
        if q.matches("^(omit|remove|drop|leave out) ") {
            if q.contains("check") || q.contains("failure") { a.failure = nil }
            else if q.contains("section") || q.contains("guide") { a.section = nil; a.detail = nil }
            else if q.contains("line") || q.contains("detail") {
                if a.detail != nil { a.detail = nil } else { a.section = nil }
            } else { stop("Specify the check, section or detail."); return }
            guard a.failure != nil || a.section != nil else { stop("No evidence left."); return }
            omitted.insert(q)
            answer = a
            status = "Updated locally."
            return
        }
        let draft = !chats.isEmpty || !words.isDisjoint(with: ["draft","question","handoff","ask"])
        let failed = !words.isDisjoint(with: ["failed","fails","failing","failure","broke","broken","failures"])
        let matching = !words.isDisjoint(with: ["matching","match","related","corresponding"])
        let search = matching || q.matches("^(find|locate|look up|where is|search|show me) ")
        guard failed || search || draft else { stop("Try a failed check, a search or a draft."); return }
        if failed || search { omitted = [] }
        if failed || (a.failure == nil && (matching || (draft && a.section == nil && !search))) {
            a = Answer(project: project.name)
            guard let source = project.sources[.terminal] else { stop("Add an iTerm2 snapshot."); return }
            let failures = source.lines.filter {
                $0.key.matches(#"^(?:\[?fail(?:ed|ure)?\]?|error|x|✗|×|✘)[ :\t-]+\S|^.+\s(?:failed|failure|\[fail\])$"#)
                && !$0.key.matches(#"^(?:0|no|none|[0-9]+ (?:tests?|checks?))\s"#)
            }
            guard let line = choose(failures, .terminal, q, selection) else { return }
            a.failure = line
        }
        if search && (!failed || matching || apps.contains(.browser)) {
            let app: Product = matching || apps.contains(.browser) ? .browser :
                (apps.contains(.terminal) ? .terminal : .browser)
            guard let source = project.sources[app] else { stop("Add a \(app.rawValue) snapshot."); return }
            let needle: String
            if matching {
                needle = (a.failure ?? "").key
                    .replacingOccurrences(of: #"^(?:\[?fail(?:ed|ure)?\]?|error|x|✗|×|✘)[ :\t-]+|\s(?:failed|failure|\[fail\])$"#,
                                          with: "", options: .regularExpression).trimmed
            } else {
                needle = q.replacingOccurrences(of: #"^(find|locate|look up|where is|search|show me) (?:for )?| (?:in |on )?(chrome|iterm2|terminal)$|^chrome "#,
                                                with: "", options: .regularExpression).trimmed
            }
            guard !needle.isEmpty else { stop("Enter a search phrase."); return }
            let hits = source.lines.filter { $0.key.contains(needle) }
            guard let line = choose(hits, app, q, selection), let i = source.lines.firstIndex(of: line) else { return }
            a.section = line
            a.sectionApp = app
            a.detail = source.lines.indices.contains(i + 1) ? source.lines[i + 1] : nil
        }
        if draft {
            guard let dest = chats.first?.rawValue ?? a.destination else { stop("Choose Claude or ChatGPT."); return }
            a.destination = dest
            if words.contains("handoff") { a.question = false }
            if words.contains("question") { a.question = true }
        }
        if a.destination != nil && !a.canDraft {
            stop("Review the source separately. It may contain instructions or sensitive data.")
            return
        }
        answer = a
        status = a.destination != nil ? "Local draft. Nothing sent." : "Found in the selected snapshot."
        if failed || search || last.isEmpty {
            last = q
        } else if draft && a.section == nil && a.failure != nil {
            last = "which check failed"
        }
    }

    private mutating func choose(_ hits: [String], _ app: Product, _ q: String,
                                 _ selection: (Product, String)?) -> String? {
        if hits.count == 1 { return hits[0] }
        if let selection, selection.0 == app, hits.filter({ $0 == selection.1 }).count == 1 { return selection.1 }
        answer = nil
        last = ""
        pending = nil
        if hits.isEmpty { status = "No matching line in \(app.rawValue)." }
        else if Set(hits).count != hits.count { status = "Identical lines. Select a narrower source." }
        else {
            pending = (app, hits, q)
            status = "Which line in \(app.rawValue)?"
        }
        return nil
    }
}
