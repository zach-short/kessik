import Foundation

/// Terminal gets a single-use review. No prompt enters shell syntax or the clipboard.
struct Handoff: Codable, Equatable, Identifiable {
    var id: UUID { workflow.id }
    let workflow: Workflow
    let executable: String
    let created: Date

    init(_ workflow: Workflow) throws {
        try workflow.validate(workflow.brief)
        guard !workflow.localOverride, let command = workflow.destination.command else { throw WorkflowError.unavailable }

        #if TEST_RECIPIENT
        let paths = [workflow.project.path + "/TestBin"]
        #else
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.npm-global/bin"]
        #endif
        guard let binary = paths.map({ $0 + "/" + command }).first(where: {
            FileManager.default.isExecutableFile(atPath: $0)
        }) else { throw WorkflowError.unavailable }
        executable = URL(fileURLWithPath: binary).resolvingSymlinksInPath().path
        self.workflow = workflow
        created = Date()
    }

    func check() throws {
        guard Date().timeIntervalSince(created) < 300 else { throw WorkflowError.expired }
        guard try Handoff(workflow).executable == executable else { throw WorkflowError.unavailable }
    }

    func prepare(helper: URL) throws -> URL {
        try check()
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let review = dir.appendingPathComponent("KessikReview")
        do {
            try fm.copyItem(at: helper, to: review)
            var approved = workflow
            if !approved.includeSuggestion { approved.suggestion = "" }
            let payload = try Handoff(approved)
            guard payload.executable == executable else { throw WorkflowError.unavailable }
            try JSONEncoder().encode(payload).write(to: dir.appendingPathComponent("review.json"), options: .withoutOverwriting)
            return review
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }
}

#if HANDOFF_TOOL
@main struct Review {
    static func main() {
        do {
            let dir = Bundle.main.executableURL!.deletingLastPathComponent()
            let url = dir.appendingPathComponent("review.json")
            let data = try Data(contentsOf: url)
            try FileManager.default.removeItem(at: url)
            let ticket = try JSONDecoder().decode(Handoff.self, from: data)
            let work = ticket.workflow
            try ticket.check()
            print("Kessik  /  \(work.destination.rawValue)")
            print(work.project.path.debugDescription)
            print(ticket.executable.debugDescription)
            print("Type send within five minutes to submit the reviewed request. Return cancels.")
            guard readLine() == "send" else { print("Cancelled. No request sent."); return }
            try ticket.check()
            guard chdir(work.project.path) == 0, try Project(URL(fileURLWithPath: ".")) == work.project else {
                throw WorkflowError.changed
            }
            // Replace this process so the interactive CLI keeps the terminal and its approval prompts.
            let status = ticket.executable.withCString { binary in
                work.brief.withCString { prompt in
                    var args: [UnsafeMutablePointer<CChar>?] = [
                        UnsafeMutablePointer(mutating: binary), UnsafeMutablePointer(mutating: prompt), nil
                    ]
                    return execv(binary, &args)
                }
            }
            if status == -1 { throw WorkflowError.unavailable }
        } catch {
            print("No request sent. \(error.localizedDescription)")
            exit(1)
        }
    }
}
#endif
