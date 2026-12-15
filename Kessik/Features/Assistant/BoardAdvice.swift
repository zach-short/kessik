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

    init(project: String, question: String, board: BoardRequest.Board, jobs: [Assistant.Job] = [],
         listing: Bool = false) {
        self.listing = listing
        self.project = project
        self.question = question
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

struct BoardSuggestions: View {
    let advice: BoardAdvice
    let show: (BoardRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !advice.question.isEmpty { Bubble(text: advice.question, mine: true) }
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
            if !advice.question.isEmpty {
                BoardOpenButton(project: advice.project) { show(BoardRequest(project: advice.project)) }
            }
        }
    }
}
