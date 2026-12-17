import Foundation

// Only a bundled topic and an explicit destination can cross into the disposable browser.
struct Diagnosis: Equatable {
    let code: String
    let explanation: String
    let reference: String
    static let topics: [Diagnosis] = {
        guard let url = Bundle.main.url(forResource: "reference", withExtension: "json", subdirectory: "Handoff"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([[String]].self, from: data) else { return [] }
        return rows.filter { $0.count == 4 }.map { Self(code: $0[0], explanation: $0[1], reference: $0[2]) }
    }()

    static func matches(_ text: String) -> [Diagnosis] {
        let terms = Set(text.terms)
        return topics.filter { terms.contains($0.code.key) }
    }

    static func inLine(_ text: String) -> Diagnosis? {
        let hits = matches(text)
        return hits.count == 1 ? hits.first : nil
    }
}

extension Desk {
    func useSelection(_ text: String) {
        guard text.utf8.count <= 150000, !text.trimmed.isEmpty else {
            stop("Choose a smaller selection of test output.")
            return
        }
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        attach(Source(app: .terminal, title: "Dropped text", lines: lines), followUp: waitingQuestion)
    }

    func attach(_ source: Source, reading: Reading? = nil, followUp: String? = nil) {
        let request = input.trimmed
        let saved = pausedRequest
        if !custom { configure(["Selection"]) }
        install(source, reading)
        guard project.sources[source.app]?.id == source.id else { return }
        pausedRequest = saved
        if !request.isEmpty { input = request }
        else if let followUp { submit(followUp) }
        else if saved.canResume { message = "New snapshot. Say Continue to use it." }
        else if source.app == .terminal { submit("What happened here?") }
    }
}
