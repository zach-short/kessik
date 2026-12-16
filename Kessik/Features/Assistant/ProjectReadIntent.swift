import Foundation

/// Chat reads only. A missing project can use the last board, but a failed match opens the picker.
enum ProjectReadIntent {
    static func mentionsBoard(_ text: String) -> Bool {
        resolve(text, names: [], previous: nil) != nil
    }

    static func resolve(_ text: String, names: [String], previous: String?) -> BoardRequest? {
        guard text.utf8.count <= 512 else { return nil }
        let query = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: #"^(?:[-*\x{2022}]|\d+[.)]) +"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?:,? (?:now|please))?[.!?]*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^(?:(?:can|could|would|will) you )?(?:please,? )?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^what (?:work is open|open work is there)\b"#, with: "open work", options: .regularExpression)
        var words = query.split(separator: " ").map(String.init)
        guard let first = words.first else { return nil }
        // Limit corrections to the verb and subject. Never edit row digits or the user's message.
        let verbs = ["show", "open", "read", "list", "view", "check"]
        if words.count > 1, first.allSatisfy(\.isLetter), !verbs.contains(first),
           !names.contains(where: { $0.lowercased() == first }),
           let verb = verbs.first(where: { oneEdit(first, $0) }) {
            words[0] = verb
        }
        for i in words.indices {
            guard words[i] == "open", i + 1 < words.count else { continue }
            let work = words[i + 1]
            if work == "work" || (work.sorted() == "work".sorted() && oneEdit(work, "work")) {
                words[i + 1] = "board"
                if i + 2 < words.count, ["is", "ni"].contains(words[i + 2]) { words[i + 2] = "in" }
            }
        }
        if !words.contains("board"), !words.contains("boards"), words.count > 1,
           let index = words.firstIndex(where: {
               $0.allSatisfy(\.isLetter) && (oneEdit($0, "board") || oneEdit($0, "boards"))
           }) {
            words[index] = "board"
        }
        let context = previous.flatMap { names.contains($0) ? $0 : nil } ?? ""
        return BoardRequest.parse(words.joined(separator: " "), unnamed: context) { phrase, _ in
            // Only a project phrase can fill this slot. Leave quotes, instructions and lists in chat.
            let name = #"^[\p{L}0-9][\p{L}0-9._-]*(?: [\p{L}0-9][\p{L}0-9._-]*)*$"#
            let other: Set<Substring> = [
                "and", "then", "or", "but", "not", "never", "no", "dont", "do", "without", "except",
                "start", "stop", "run", "close", "delete", "remove", "archive", "add", "create", "fix",
                "edit", "change", "update", "push", "launch", "implement", "approve", "deny", "send",
                "write", "move", "task", "row", "board", "tell", "explain", "why", "how", "about"
            ]
            guard phrase.range(of: name, options: .regularExpression) != nil,
                  other.isDisjoint(with: phrase.split(separator: " ")) else { return nil }
            return project(phrase, names: names)
        }
    }

    /// Use only a listed project. Ignore spaces and separators after checking the literal spelling.
    /// Empty when no single listed project matches.
    static func project(_ phrase: String, names: [String]) -> String {
        func key(_ name: String) -> String {
            name.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        let target = key(phrase)
        let literal = names.filter { $0.lowercased() == phrase }
        if !literal.isEmpty { return literal.count == 1 ? literal[0] : "" }
        let exact = names.filter { key($0) == target }
        if !exact.isEmpty { return exact.count == 1 ? exact[0] : "" }
        guard target.count >= 3, target.contains(where: \.isLetter) else { return "" }
        let digits = target.filter(\.isNumber)
        let candidates = names.filter { name in
            let candidate = key(name)
            return candidate.hasPrefix(target) ||
                (target.count >= 4 && candidate.count >= 4 &&
                 candidate.filter(\.isNumber) == digits && oneEdit(target, candidate))
        }
        return candidates.count == 1 ? candidates[0] : ""
    }

    /// One insertion, deletion, substitution or adjacent key swap.
    private static func oneEdit(_ lhs: String, _ rhs: String) -> Bool {
        guard abs(lhs.count - rhs.count) <= 1 else { return false }
        let first = zip(lhs, rhs).prefix { $0 == $1 }.count
        let a = lhs.dropFirst(first)
        let b = rhs.dropFirst(first)
        if a.count != b.count {
            return a.count > b.count ? a.dropFirst() == b : a == b.dropFirst()
        }
        return a.dropFirst() == b.dropFirst() ||
            (a.prefix(2).elementsEqual(b.prefix(2).reversed()) && a.dropFirst(2) == b.dropFirst(2))
    }
}
