import Foundation

/// The caller supplies test text only. The executable does not open a source path or choose a live window.
enum Replay {
    struct Input: Decodable {
        struct Fixture: Decodable {
            let name: String
            let terminal: [String]
            let chrome: [String]
            var project: Project {
                Project(name: name, sources: [
                    .terminal: Source(app: .terminal, title: "Terminal", lines: terminal),
                    .browser: Source(app: .browser, title: "Guide", lines: chrome)
                ])
            }
        }
        let projects: [Fixture]
        let requests: [String]
    }

    struct Output: Encodable {
        let project: String
        let status: String
        let choices: [String]
        let destination: String?
        let body: String?
        let section: String?
        let windowProposal: String?
    }

    static func run() throws {
        let bytes = FileHandle.standardInput.readData(ofLength: 400001)
        let input = try JSONDecoder().decode(Input.self, from: bytes)
        guard bytes.count <= 400000, (1...2).contains(input.projects.count),
              Set(input.projects.map { $0.name.key }).count == input.projects.count,
              input.projects.allSatisfy({ !$0.name.trimmed.isEmpty && $0.name.count <= 30 &&
                  ($0.terminal + $0.chrome).allSatisfy({ $0.utf8.count <= 1200 && !$0.contains(where: \.isNewline) }) }),
              input.requests.count <= 64 else { throw CocoaError(.fileReadCorruptFile) }
        var turn = Conversation(input.projects.map(\.project))
        let results = input.requests.map { query in
            turn.ask(query)
            return Output(project: turn.project.name, status: turn.status, choices: turn.choices,
                          destination: turn.answer?.destination, body: turn.answer?.body, section: turn.answer?.section, windowProposal: turn.show?.rawValue)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(results))
    }
}
