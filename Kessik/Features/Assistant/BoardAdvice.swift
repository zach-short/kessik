import SwiftUI

extension Assistant.Card {
    var boardRequest: BoardRequest? {
        guard writer == "board-row", let boardRef, let head = boardRef.split(separator: ":").first,
              let number = Int(head), (1...999999).contains(number) else { return nil }
        return BoardRequest(project: repo, number: number)
    }
}

extension BoardRequest.Row {
    var reference: String? {
        guard status == "OPEN", blocker == nil, let tier, let stamp,
              Assistant.tiers.contains(where: { $0.name == tier }),
              stamp.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) != nil else { return nil }
        return "\(id):\(stamp)"
    }

    func inspection(project: String) -> [String: Any]? {
        guard reference != nil, let prompt, !prompt.isEmpty, let tier, let stamp else { return nil }
        return ["name": project, "flags": ["board"], "row": id, "tier": tier, "stamp": stamp]
    }

    func approval(_ card: Assistant.Card) -> [String: Any]? {
        guard card.writer == "board-row", card.status == "proposed", card.archivedAt == nil,
              let message = card.messageId, message > 0, let reference, reference == card.boardRef,
              let tier, tier == card.tier, inspection(project: card.repo) != nil else { return nil }
        return ["recipe": "board-row", "ref": reference, "message": message, "path": card.path, "tier": tier]
    }
}

struct BoardAdvice: Identifiable {
    let id = UUID()
    let project: String
    let question: String
    let rows: [BoardRequest.Row]
    let unavailable: BoardRequest.Row?
    let openCount: Int
    let readyCount: Int
    let listing: Bool
    /// What the owner typed for this answer. A correction keeps the original question for ranking.
    let said: String
    /// Projects answered earlier in this board subject, oldest first. A topic change clears them.
    let earlier: [String]
    /// The row the owner last opened from this list.
    var picked: Int?
    /// Why the last short reply could not be resolved. Nothing was sent or opened.
    var note: String?

    init(project: String, question: String, board: BoardRequest.Board, jobs: [Assistant.Job] = [],
         listing: Bool = false, said: String? = nil, after shown: BoardAdvice? = nil) {
        self.listing = listing
        self.project = project
        self.question = question
        self.said = said ?? question
        earlier = shown.map { ($0.earlier + [$0.project]).filter { $0 != project } } ?? []
        let open = board.rows.filter { $0.status == "OPEN" }
        openCount = open.count
        let candidates = open.filter { row in
            row.reference != nil && !jobs.contains { BoardRequest.activeRow($0, project: project) == row.id }
        }
        readyCount = candidates.count
        unavailable = open.first(where: { $0.blocker != nil })
        if listing {
            rows = Array(open.prefix(3))
            return
        }
        let words = Self.focus(question, project: project)
        let ranked = candidates.sorted { a, b in
            let left = Self.matches(a, words).count
            let right = Self.matches(b, words).count
            if left != right { return left > right }
            if (a.unlocks ?? 0) != (b.unlocks ?? 0) { return (a.unlocks ?? 0) > (b.unlocks ?? 0) }
            if (a.recent ?? 0) != (b.recent ?? 0) { return (a.recent ?? 0) > (b.recent ?? 0) }
            return a.id < b.id
        }
        rows = Array(ranked.prefix(3))
    }

    private static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isNumber && !$0.isLetter }.map(String.init))
    }

    private static func focus(_ question: String, project: String) -> Set<String> {
        let common = "what which would could should work start next tonight today recommend row rows board task tasks open ready please first project give pick suggest ideas focus about"
        return words(question).subtracting(words(common + " " + project)).filter { $0.count > 3 }
    }

    private static func matches(_ row: BoardRequest.Row, _ focus: Set<String>) -> [String] {
        focus.intersection(words(row.title + " " + (row.summary ?? "") + " " + row.files)).sorted()
    }

    func reason(_ row: BoardRequest.Row) -> String {
        var reasons: [String] = []
        let matches = Self.matches(row, Self.focus(question, project: project))
        if !matches.isEmpty { reasons.append("Matches \(matches.joined(separator: ", ")).") }
        if let count = row.unlocks, count > 0 {
            reasons.append(count == 1 ? "One other row waits only on this one." : "\(count) other rows wait only on this one.")
        }
        if let count = row.recent, count > 0 {
            reasons.append(count == 1 ? "One recent commit shares terms with this row." : "\(count) recent commits share terms with this row.")
        }
        if reasons.isEmpty {
            reasons.append(["", "-"].contains(row.waits) ? "No listed prerequisites." : "The listed prerequisites are complete.")
        }
        return reasons.joined(separator: " ")
    }

    static func requested(_ text: String) -> Bool {
        let query = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard query.range(of: #"\b(readme|read me|do not|don't)\b"#, options: .regularExpression) == nil else { return false }
        if query.range(of: #"^(?:please )?(?:read|check|look at) .*\bboard\b.*\b(?:recommend|suggest|pick)\b"#, options: .regularExpression) != nil { return true }
        let lead = #"^(?:[-*] )?(?:(?:can|could|would) you )?(?:please )?(?:what (?:should|could|can) (?:we|i|you) (?:work on|tackle|do|start)|what(?: is|'s) next|(?:what|which) (?:board )?(?:rows?|tasks?) (?:should|would|could|do|can|to)|(?:recommend|suggest|pick|prioritize)(?: me)? (?:a |some |the |an |next |open |best )*(?:board |project )?(?:rows?|tasks?|work|what to work on)|what do you recommend)\b"#
        return query.range(of: lead, options: .regularExpression) != nil
    }

    /// A project recommendation stays on the board path even before the first repo sync.
    /// An empty project opens the picker. Never substitute a commit-based suggestion.
    static func recommendation(_ text: String, names: [String], previous: String?) -> BoardRequest? {
        guard requested(text) else { return nil }
        if let project = ProjectInspection.resolve(text, names: names) {
            return BoardRequest(project: project)
        }
        if let previous, followUp(text) { return BoardRequest(project: previous) }
        let intent = #"\b(board|rows?|passoff|work\s+on|(?:next|tasks?)\s+(?:in|for|on))\b"#
        guard text.range(of: intent, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return BoardRequest(project: "")
    }

    static func followUp(_ text: String) -> Bool {
        text.range(of: #"^(?:what (?:should (?:we|i) (?:work on|do|start)|do you recommend)|which (?:row|one) (?:should (?:we|i) start|do you recommend)|recommend a row|what(?: is|'s) next)(?: next)?[?.!]*$"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func start(_ text: String, names: [String], previous: BoardAdvice?, lastProject: String? = nil) -> BoardRequest? {
        let body = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let pattern = #"^(?:[-*] )?(?:(?:can|could|would) you )?(?:please )?(?:start|implement|work on|do|run|take|launch) (?:the )?(?:board )?(?:row|item) #?([1-9][0-9]{0,5})(?: (?:in|for|on|from) (.+?))?[.!?]?$"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let hit = regex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
           let digits = Range(hit.range(at: 1), in: body), let number = Int(body[digits]) {
            if let name = Range(hit.range(at: 2), in: body) {
                return BoardRequest.parse("Read row \(number) in \(body[name])", names: names)
            }
            return BoardRequest(project: previous?.project ?? lastProject ?? "", number: number)
        }
        if body.range(of: #"^(?:start|do|implement|run|work on) .+ (?:row|item) #?[1-9][0-9]{0,5}[.!?]?$"#,
                      options: .regularExpression) != nil {
            let lookup = body.replacingOccurrences(of: #"^(?:start|do|implement|run|work on) "#, with: "read ", options: .regularExpression)
            return BoardRequest.parse(lookup, names: names)
        }
        guard let previous else { return nil }
        let forms = ["first|one|1|1st|recommended|it|that", "second|two|2|2nd", "third|three|3|3rd"]
        for (index, row) in previous.rows.enumerated() {
            let choice = #"^(?:(?:start|do|take|run|open|show|choose|go with) )?(?:the )?(?:option )?(?:"# + forms[index] + #")(?: one| row)?[.!?]?$"#
            if body.range(of: choice, options: .regularExpression) != nil {
                return BoardRequest(project: previous.project, number: row.id)
            }
        }
        return nil
    }
}

/// Item 171: a short reply about the list on screen. Each case only opens a page, reads a board or
/// changes what Chat shows. None of them sends a message, prepares a row or starts work.
enum BoardTurn: Equatable {
    /// A row from the list as the owner saw it. Opens that row's page.
    case pick(BoardRequest)
    /// The same question for another project. Reads that board only.
    case reask(BoardRequest)
    /// The reference has no single answer. Say why and keep the list.
    case unresolved(String)
    /// The owner dropped the request.
    case cancel
}

extension BoardAdvice {
    /// Reads a reply against this list. Nil means another subject, which goes on as before.
    func turn(_ text: String, names: [String]) -> BoardTurn? {
        var body = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: #"[.!?]+$"#, with: "", options: .regularExpression)
        guard !body.isEmpty, body.utf8.count <= 160 else { return nil }
        let cancel = #"^(?:never ?mind|cancel(?: (?:that|it|this|the request))?|forget (?:it|that|about it)|scratch that|skip (?:it|that)|leave it|drop it|none of (?:them|these|those)|(?:don't|do not) (?:start|do|open|run) (?:it|that|anything|any of (?:it|them|these|those)))(?:[,;.] |$)"#
        var cancelled = false
        while let hit = body.range(of: cancel, options: .regularExpression) {
            cancelled = true
            body = String(body[hit.upperBound...])
        }
        if cancelled { return body.isEmpty ? .cancel : nil }
        // Strip the words that mark a correction. Only what is left names the reference.
        let lead = #"^(?:no|nope|sorry|oops|oh|actually|wait|ok|okay|hmm|instead|rather|i mean|i meant|make (?:it|that)|not (?:that|this)(?: one)?|wrong (?:one|row|item|project|board|repo)|change (?:it|that) to|switch to)(?:[,;:.]? |$)"#
        var corrected = false
        var aboutProject = false
        while let hit = body.range(of: lead, options: .regularExpression) {
            corrected = true
            aboutProject = aboutProject || body[hit].range(of: #"project|board|repo"#, options: .regularExpression) != nil
            body = String(body[hit.upperBound...])
        }
        let tail = #"(?:,? (?:instead|please|then))+$"#
        if body.range(of: tail, options: .regularExpression) != nil {
            corrected = true
            body = body.replacingOccurrences(of: tail, with: "", options: .regularExpression)
        }
        guard !body.isEmpty else { return nil }
        let verb = #"^(?:(?:start|do|take|run|open|show|choose|pick|use|try|read|check|go with) )?(?:the |that )?"#
        let otherProject = verb + #"other (?:project|board|repo)(?:'s (?:board|rows|list))?$"#
        let otherOne = verb + #"other (?:one|row|item|option)$"#
        if body.range(of: otherProject, options: .regularExpression) != nil ||
            (aboutProject && body.range(of: otherOne, options: .regularExpression) != nil) {
            return other(names: names)
        }
        if body.range(of: otherOne, options: .regularExpression) != nil {
            if rows.count == 2, let picked, let row = rows.first(where: { $0.id != picked }), rows.contains(where: { $0.id == picked }) {
                return .pick(BoardRequest(project: project, number: row.id))
            }
            return .unresolved("Which row? Say first, second or third, or tap a row.")
        }
        let words = ["first|one|1|1st", "second|two|2|2nd", "third|three|3|3rd", "fourth|four|4|4th", "fifth|five|5|5th"]
        let noun = #"(?: (?:one|row|item|option|suggestion|recommendation|on the list|in the list|from the list))?$"#
        for (index, form) in (words + ["last"]).enumerated() {
            guard body.range(of: verb + #"(?:option |number |no\.? )?(?:"# + form + ")" + noun,
                             options: .regularExpression) != nil else { continue }
            let position = index == words.count ? rows.count - 1 : index
            guard rows.indices.contains(position) else {
                return .unresolved(rows.count == 1 ? "This list shows one row. Tap it or name another project." :
                    "This list shows \(rows.count) rows. Say which one, or tap it.")
            }
            return .pick(BoardRequest(project: project, number: rows[position].id))
        }
        // A named project counts only as a correction, so a plain project word stays in chat.
        guard corrected else { return nil }
        let phrase = body.replacingOccurrences(of: verb + #"(?:(?:board|rows|list) )?(?:for |in |on |of )?(?:the )?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?:'s)?(?: (?:project|board|repo|one|rows|list))?$"#, with: "", options: .regularExpression)
        guard phrase.range(of: #"^[\p{L}0-9][\p{L}0-9._-]*(?: [\p{L}0-9][\p{L}0-9._-]*)?$"#, options: .regularExpression) != nil else { return nil }
        let name = ProjectReadIntent.project(phrase, names: names)
        if name.isEmpty {
            let close = names.filter { ProjectReadIntent.project(phrase, names: [$0]) == $0 }
            return close.count > 1 ? .unresolved("Which project: \(Self.choices(close))?") : nil
        }
        guard name != project else { return .unresolved("This list is already for \(project).") }
        return .reask(BoardRequest(project: name))
    }

    /// The project asked about earlier in this subject wins. Without one, the only similar name.
    private func other(names: [String]) -> BoardTurn {
        if let earlier = earlier.last, names.contains(earlier) {
            return .reask(BoardRequest(project: earlier))
        }
        let similar = names.filter { $0 != project && Self.similar($0, project) }
        if similar.count == 1 { return .reask(BoardRequest(project: similar[0])) }
        if similar.isEmpty { return .unresolved("Which project did you mean? Name it and I will read its board.") }
        return .unresolved("Which project: \(Self.choices(similar))?")
    }

    private static func choices(_ names: [String]) -> String {
        let sorted = names.sorted()
        return sorted.count > 1 ? sorted.dropLast().joined(separator: ", ") + " or " + sorted.last! : sorted.joined()
    }

    /// Shares the first word of at least three letters, or one name extends the other.
    static func similar(_ lhs: String, _ rhs: String) -> Bool {
        func parts(_ name: String) -> [String] {
            name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        let a = parts(lhs), b = parts(rhs)
        guard let x = a.first, let y = b.first else { return false }
        if x == y { return x.count >= 3 }
        let (short, long) = x.count < y.count ? (x, y) : (y, x)
        return short.count >= 3 && long.hasPrefix(short)
    }
}

struct BoardSuggestions: View {
    let advice: BoardAdvice
    let show: (BoardRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !advice.said.isEmpty { Bubble(text: advice.said, mine: true) }
            Text("\(advice.project) · \(advice.openCount) open · \(advice.readyCount) available")
                .font(.appFootnote).foregroundStyle(Theme.textSecondary)
            if advice.openCount == 0 {
                Text("There are no open rows on this board.").font(.appBody)
            } else if advice.rows.isEmpty, let row = advice.unavailable {
                Button { show(BoardRequest(project: advice.project, number: row.id)) } label: {
                    Text(verbatim: "#\(row.id) · \(row.title)")
                }.buttonStyle(.plain)
                Text(verbatim: row.blocker ?? "Check the assignment on the board.").font(.appFootnote)
            } else if advice.rows.isEmpty {
                Text("No row is available for this worker. Open the board to check assignments and dependencies.")
                    .font(.appBody)
            }
            ForEach(advice.rows) { row in
                Button { show(BoardRequest(project: advice.project, number: row.id)) } label: {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(!advice.listing && row.id == advice.rows.first?.id ? "Recommended · #\(row.id)" : "Row #\(row.id)")
                            .font(.appFootnote.weight(.semibold)).foregroundStyle(Theme.accent)
                        Text(verbatim: row.title).font(.appBody.weight(.semibold))
                        if !advice.listing, let summary = row.summary, row.id == advice.rows.first?.id {
                            Text(verbatim: summary).font(.appSubheadline).lineLimit(4)
                        }
                        if advice.listing {
                            if let blocker = row.blocker {
                                Text(verbatim: blocker).font(.appFootnote).foregroundStyle(Theme.textSecondary)
                            }
                        } else {
                            Text(advice.reason(row)).font(.appFootnote).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let note = advice.note { Text(verbatim: note).font(.appBody) }
            if !advice.question.isEmpty {
                BoardOpenButton(project: advice.project) { show(BoardRequest(project: advice.project)) }
            }
        }
    }
}
