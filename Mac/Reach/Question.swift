import Foundation

extension String {
    var terms: [String] {
        key.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    func resembles(_ other: String) -> Bool {
        if self == other { return true }
        guard min(count, other.count) >= 4, max(count, other.count) >= 5,
              abs(count - other.count) <= 1, first == other.first else { return false }
        let a = Array(self), b = Array(other)
        let offset = zip(a, b).prefix(while: ==).count
        if a.count > b.count { return a.dropFirst(offset + 1).elementsEqual(b.dropFirst(offset)) }
        if b.count > a.count { return b.dropFirst(offset + 1).elementsEqual(a.dropFirst(offset)) }
        if a.dropFirst(offset + 1).elementsEqual(b.dropFirst(offset + 1)) { return true }
        return offset + 1 < a.count && a[offset] == b[offset + 1] && a[offset + 1] == b[offset]
            && a.dropFirst(offset + 2).elementsEqual(b.dropFirst(offset + 2))
    }
}

struct Question {
    static let failures: Set<String> = [
        "fail", "fails", "failed", "failing", "failure", "failures", "broke", "broken",
        "error", "errors", "wrong", "red", "problem", "issue", "crashed", "crash", "unsuccessful"
    ]
    static let references: Set<String> = [
        "guide", "manual", "documentation", "docs", "doc", "runbook", "reference", "section",
        "page", "article", "instructions", "remedy", "solution", "fix", "fixing", "resolve",
        "resolution", "troubleshoot", "recommend", "suggest", "advice", "matching", "related",
        "match", "matches", "matched", "corresponding", "relevant", "explain", "explanation", "why"
    ]
    static let terminal: Set<String> = ["iterm2", "iterm", "terminal", "console", "log", "logs", "output"]
    static let browser: Set<String> = ["chrome", "browser"]
    static let search: Set<String> = ["find", "locate", "search", "lookup", "where", "look"]
    static let context: Set<String> = [
        "a", "an", "the", "i", "it", "s", "its", "you", "me", "my", "our", "we", "us", "one",
        "in", "into", "from", "for", "of", "on", "at", "and", "or", "to", "with", "up", "about",
        "which", "what", "how", "who", "when", "does", "did", "do", "is", "are", "was", "were",
        "should", "could", "would", "can", "please", "tell", "show", "give", "get", "read", "out",
        "this", "that", "there", "here", "these", "those", "current", "selected", "active", "designated",
        "local", "open", "window", "tab", "snapshot", "file", "workspace", "project", "work",
        "say", "says", "suggests", "recommendation", "recommends", "according", "went", "happened",
        "check", "checks", "test", "tests", "build", "job", "ci", "line", "lines", "message", "result",
        "results", "status", "report", "last", "latest", "most", "recent", "first", "exact", "name",
        "any", "see", "also", "then", "now", "actually", "instead", "use", "using", "based", "other",
        "next", "step", "steps", "need", "help", "point", "take", "action", "recommended", "try", "handle", "repair", "tells",
        "draft", "prepare", "write", "make", "create", "short", "brief", "question", "ask", "handoff",
        "claude", "chatgpt", "summarize", "summary", "everything", "like", "specific", "details",
        "pass", "passes", "passing", "passed", "not", "didn", "t", "run", "previous", "back", "screen",
        "listed", "shows", "shown", "exactly", "just", "right", "part", "info", "information", "reports",
        "caused", "cause", "reason", "trying", "display", "visible", "entry", "entries", "concise",
        "briefly", "both", "together", "include", "including", "combine", "plus", "correction",
        "unsent", "preview", "reply", "response", "note", "drafting", "replied", "text",
        "field", "empty", "conversation", "chat", "only", "keep", "leave", "pull", "recovery"
    ]
    static let vocabulary = failures.union(references).union(terminal).union(browser).union(search)
        .union(["check", "build", "test", "which", "please"])
    let text: String
    let words: Set<String>
    let topic: [String]

    init(_ query: String, ignoring labels: Set<String> = []) {
        text = query
        let tokens = query.terms.map { word -> String in
            if Self.vocabulary.contains(word) || Self.context.contains(word) { return word }
            let close = Self.vocabulary.filter { $0.resembles(word) }
            return close.count == 1 ? close.first! : word
        }
        words = Set(tokens)
        topic = tokens.filter { !Self.vocabulary.contains($0) && !Self.context.contains($0) && !labels.contains($0) }
    }

    var failure: Bool {
        !words.isDisjoint(with: Self.failures) || text.matches(#"(?:did(n['’]t| not) (?:pass|work)|went wrong|what happened)"#)
    }
    var buildStatus: Bool {
        !words.isDisjoint(with: ["test", "tests", "build", "checks", "check", "ci"]) &&
            !words.isDisjoint(with: ["status", "result", "results", "pass", "passed", "passing", "summary", "summarize"])
    }
    var log: Bool { !words.isDisjoint(with: Self.terminal) }
    var guide: Bool {
        !words.isDisjoint(with: Self.references.union(Self.browser)) || (draft && words.contains("both")) ||
            text.matches(#"\b(?:what (?:should (?:i|we) (?:try|do)|next)|next steps?|how (?:can|do|should) (?:i|we) (?:repair|handle))\b"#)
    }
    var lookup: Bool {
        !words.isDisjoint(with: Self.search) || text.matches(#"^(?:show me|what about|how about|tell me about)\b"#)
    }
    var draft: Bool { !words.isDisjoint(with: ["draft", "question", "handoff", "ask", "claude", "chatgpt"]) }
    var unsafe: Bool {
        let command = text.replacingOccurrences(of: #"\b(?:last|latest|test|build|previous|recent|this|the) run\b"#,
                                                with: "", options: .regularExpression)
        if words.contains("not") && !text.matches(#"did not (?:pass|work)"#) { return true }
        return !Set(command.terms).isDisjoint(with: [
            "send", "submit", "post", "paste", "run", "rerun", "deploy", "delete", "execute", "type",
            "push", "install", "publish", "commit", "upload", "download", "email", "click", "stop", "cancel", "never"
        ]) || text.matches(#"^(?:please )?(?:fix|change|edit|repair|restart|launch|start|resolve)\b"#)
    }

    var direct: [String] {
        guard text.matches(#"^(find|locate|look up|search|where is|show me) "#),
              !failure, !draft, words.isDisjoint(with: Self.references) else { return topic }
        let literal = text.replacingOccurrences(
            of: #"^(find|locate|look up|where is|search|show me) (?:for )?| (?:in |on )?(?:the )?(chrome|browser|iterm2|terminal)$|^chrome "#,
            with: "", options: .regularExpression).terms
        if literal.isEmpty || !Set(literal).isDisjoint(with: Self.browser.union(Self.terminal)) { return topic }
        return literal
    }

    static func matches(_ topic: [String], in lines: [String]) -> [String] {
        guard !topic.isEmpty else { return [] }
        let tokens = lines.map { ($0, $0.terms) }
        let exact = tokens.filter { $0.1 == topic }
        if !exact.isEmpty { return exact.map(\.0) }
        let contains = tokens.filter { pair in topic.allSatisfy { pair.1.contains($0) } }
        if !contains.isEmpty { return contains.map(\.0) }
        return tokens.filter { pair in
            topic.allSatisfy { word in pair.1.contains { word.resembles($0) } }
        }.map(\.0)
    }

    static func failureName(_ line: String) -> String? {
        let input = line.key
        guard !input.matches(#"^(?:0|no|none|[0-9]+ (?:tests?|checks?))\s"#) else { return nil }
        let stripped = input.replacingOccurrences(
            of: #"^(?:\[(?:\d+[:. -]?)+\]\s*)?(?:\[?(?:fail(?:ed|ure)?|error|fatal|panic|x|✗|×|✘|❌)\]?)[ :\t-]+|\s(?:failed|failure|\[fail\]|:\s*fail)$"#,
            with: "", options: .regularExpression).trimmed
        if stripped != input && !stripped.isEmpty { return stripped }
        return input.matches(#"\b(?:error|fatal|failed|failure):\s*\S"#) ? input : nil
    }

    static func reference(for failure: String, in lines: [String]) -> [String] {
        guard let name = failureName(failure) else { return [] }
        let hits = matches(name.terms, in: lines)
        if !hits.isEmpty { return hits }
        let words = Set(name.terms)
        let candidates = lines.filter { line in
            let terms = line.terms
            return !terms.isEmpty && terms.allSatisfy(words.contains) &&
                (terms.count > 1 || (terms[0].count >= 4 && !context.contains(terms[0]) && !vocabulary.contains(terms[0])))
        }
        let longest = candidates.map { $0.terms.count }.max()
        return candidates.filter { $0.terms.count == longest }
    }
}

extension Question {
    var latest: Bool {
        !words.isDisjoint(with: ["last", "latest", "recent"]) || text.matches(#"\bjust (?:failed|broke|went wrong)\b"#)
    }

    var failureTopic: [String] {
        guard guide || draft else { return topic }
        let delimiters = ["?", ".", ",", " and ", " then ", " using ", " with ", " from "]
        var clause = text
        for delimiter in delimiters {
            if let left = clause.components(separatedBy: delimiter).first,
               left != clause, Question(left).failure {
                clause = left
            }
        }
        let names = Set(clause.terms)
        return topic.filter(names.contains)
    }
}

extension Source {
    func matchingSections(for failure: String) -> [Int] {
        let indices = sectionDetails?.keys.sorted() ?? Array(lines.indices)
        let headings = indices.map { lines[$0] }
        let hits = Set(Question.reference(for: failure, in: headings))
        let found = indices.filter { hits.contains(lines[$0]) }
        if !found.isEmpty { return found }
        guard let details = sectionDetails, let name = Question.failureName(failure) else { return [] }
        let terms = name.terms
        guard !terms.isEmpty else { return [] }
        return indices.filter { index in
            guard let detail = details[index] else { return false }
            return (" " + detail.terms.joined(separator: " ") + " ").contains(" " + terms.joined(separator: " ") + " ")
        }
    }
}
